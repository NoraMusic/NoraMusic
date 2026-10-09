import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/agent/application/agent_responses_client.dart';

class _ResponseAdapter implements HttpClientAdapter {
  _ResponseAdapter(this.body);

  final ResponseBody body;
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return body;
  }

  @override
  void close({bool force = false}) {}
}

String _event(String type, Map<String, dynamic> data) =>
    'event: $type\ndata: ${jsonEncode({'type': type, ...data})}\n\n';

void main() {
  test(
    'connection probe parses Dio Uint8List SSE and sends DeepSeek options',
    () async {
      const call = {
        'id': 'fc_probe',
        'type': 'function_call',
        'call_id': 'call_probe',
        'name': 'agent_connection_probe',
        'arguments': '{}',
      };
      final payload =
          _event('response.output_item.added', {'item': call}) +
          _event('response.function_call_arguments.done', {
            'item_id': 'fc_probe',
            'arguments': '{}',
          }) +
          _event('response.completed', {
            'response': {
              'status': 'completed',
              'output': [call],
            },
          });
      final bytes = utf8.encode(payload);
      final adapter = _ResponseAdapter(
        ResponseBody(
          Stream<Uint8List>.fromIterable([
            for (var i = 0; i < bytes.length; i += 7)
              Uint8List.fromList(
                bytes.sublist(i, (i + 7).clamp(0, bytes.length)),
              ),
          ]),
          200,
          headers: {
            'content-type': ['text/event-stream'],
          },
        ),
      );
      final client = AgentResponsesClient(
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-flash',
        apiKey: 'test-key',
        dio: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(client.close);

      await client.testConnection();

      expect(adapter.request!.uri.path, '/responses');
      expect(adapter.request!.headers['authorization'], 'Bearer test-key');
      expect(adapter.request!.data['reasoning'], {'effort': 'none'});
      expect(adapter.request!.data['store'], false);
    },
  );

  AgentResponsesClient clientFor(
    String body, {
    int status = 200,
    bool sse = true,
  }) {
    final adapter = _ResponseAdapter(
      ResponseBody.fromString(
        body,
        status,
        headers: {
          'content-type': [sse ? 'text/event-stream' : 'application/json'],
        },
      ),
    );
    final client = AgentResponsesClient(
      baseUrl: 'https://example.com/v1',
      model: 'test-model',
      apiKey: 'test-secret-key',
      dio: Dio()..httpClientAdapter = adapter,
    );
    addTearDown(client.close);
    return client;
  }

  test('normal streamed text and reasoning history survive decoding', () async {
    const output = [
      {
        'type': 'reasoning',
        'content': [
          {'type': 'reasoning_text', 'text': 'context'},
        ],
      },
      {
        'type': 'message',
        'role': 'assistant',
        'content': [
          {'type': 'output_text', 'text': '你好'},
        ],
      },
    ];
    final client = clientFor(
      _event('response.output_text.delta', {'delta': '你好'}) +
          _event('response.completed', {
            'response': {'status': 'completed', 'output': output},
          }),
    );
    final deltas = <String>[];
    final response = await client.send(
      input: const [],
      tools: const [],
      onText: deltas.add,
    );
    expect(response.text, '你好');
    expect(deltas, ['你好']);
    expect(response.outputItems, output);
  });

  test('JSON response returned to a streaming request is parsed', () async {
    final client = clientFor(
      jsonEncode({
        'status': 'completed',
        'output': [
          {
            'type': 'function_call',
            'call_id': 'probe',
            'name': 'agent_connection_probe',
            'arguments': '{}',
          },
        ],
      }),
      sse: false,
    );
    await client.testConnection();
  });

  test(
    'HTTP errors include the provider reason and redact the configured key',
    () async {
      final client = clientFor(
        jsonEncode({
          'error': {'message': 'Invalid request; credential test-secret-key'},
        }),
        status: 400,
        sse: false,
      );
      await expectLater(
        client.send(input: const [], tools: const []),
        throwsA(
          isA<AgentProtocolException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('HTTP 400'),
              contains('Invalid request'),
              isNot(contains('test-secret-key')),
            ),
          ),
        ),
      );
    },
  );

  test(
    'failed SSE response surfaces provider error instead of false success',
    () async {
      final client = clientFor(
        _event('response.failed', {
          'response': {
            'status': 'failed',
            'error': {'message': 'invalid tool schema'},
          },
        }),
      );
      await expectLater(
        client.send(input: const [], tools: const []),
        throwsA(
          isA<AgentProtocolException>().having(
            (e) => e.message,
            'message',
            contains('invalid tool schema'),
          ),
        ),
      );
    },
  );

  test(
    'incomplete SSE response never returns partial tool calls for execution',
    () async {
      final client = clientFor(
        _event('response.output_item.added', {
              'item': {
                'id': 'partial',
                'type': 'function_call',
                'call_id': 'partial',
                'name': 'play_track',
              },
            }) +
            _event('response.incomplete', {
              'response': {
                'status': 'incomplete',
                'incomplete_details': {'reason': 'max_output_tokens'},
              },
            }),
      );
      await expectLater(
        client.send(input: const [], tools: const []),
        throwsA(
          isA<AgentProtocolException>().having(
            (e) => e.message,
            'message',
            contains('输出长度上限'),
          ),
        ),
      );
    },
  );

  test('disconnected SSE response never reports a successful probe', () async {
    final client = clientFor(
      _event('response.output_text.delta', {'delta': 'partial'}),
    );
    await expectLater(
      client.send(input: const [], tools: const []),
      throwsA(
        isA<AgentProtocolException>().having(
          (e) => e.message,
          'message',
          contains('响应流中断'),
        ),
      ),
    );
  });
}
