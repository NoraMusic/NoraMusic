import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';

/// Agent 协议层异常，承载面向用户展示的中文错误信息。
final class AgentProtocolException implements Exception {
  /// 创建一个携带展示文案的协议异常。
  const AgentProtocolException(this.message);

  final String message;

  /// 异常文案即为可直接展示给用户的错误消息。
  @override
  String toString() => message;
}

/// SSE 流两次数据之间的最大空闲时长；超时视为响应流中断。
const _agentStreamIdleTimeout = Duration(seconds: 45);

/// Responses API 的轻量适配器。它刻意只向编排层暴露文本增量和带类型的
/// 工具调用，厂商原始响应报文一律留在本适配器内部处理。
final class AgentResponsesClient {
  /// 创建客户端；未注入 Dio 时自建带连接/发送/接收超时的实例。
  AgentResponsesClient({
    required this.baseUrl,
    required this.model,
    this.apiKey,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 90),
               headers: const {'content-type': 'application/json'},
             ),
           );

  /// Responses 服务的 API Base URL。
  final String baseUrl;
  /// 使用的模型名称。
  final String model;
  /// 可选的 API Key，仅用于组装 Bearer 鉴权头。
  final String? apiKey;
  final Dio _dio;

  /// 解析并规范化出 /responses 端点地址。
  /// 容忍末尾多余斜杠与尚未包含 /responses 的基地址，非法地址直接抛协议异常。
  Uri get endpoint {
    final raw = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (raw.isEmpty) throw const AgentProtocolException('请先填写 API Base URL');
    final uri = Uri.tryParse(raw);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      throw const AgentProtocolException('API Base URL 必须是有效的 HTTP(S) 地址');
    }
    return uri.path.endsWith('/responses')
        ? uri
        : uri.replace(path: '${uri.path.isEmpty ? '' : uri.path}/responses');
  }

  /// 组装 Responses API 请求体。固定关闭服务端会话存储（store: false）并
  /// 限制输出长度，tool_choice/reasoning 仅在传入时才加入报文。
  Map<String, dynamic> _body({
    required List<Map<String, dynamic>> input,
    required List<Map<String, dynamic>> tools,
    required bool stream,
    Map<String, dynamic>? toolChoice,
    Map<String, dynamic>? reasoning,
  }) => {
    'model': model.trim(),
    'input': input,
    'tools': tools,
    'stream': stream,
    'store': false,
    'max_output_tokens': 16384,
    ...?toolChoice == null ? null : {'tool_choice': toolChoice},
    ...?reasoning == null ? null : {'reasoning': reasoning},
  };

  /// 发起一轮 Agent 请求并返回聚合后的响应。
  /// 优先按 SSE 流式解析并逐段回调文本增量；若服务端返回普通 JSON
  /// （content-type 不是 text/event-stream），则整体读完后再按 JSON 解析。
  /// 网络、超时与协议错误统一转换为 AgentProtocolException。
  Future<AgentResponse> send({
    required List<Map<String, dynamic>> input,
    required List<Map<String, dynamic>> tools,
    Map<String, dynamic>? toolChoice,
    Map<String, dynamic>? reasoning,
    void Function(String delta)? onText,
    CancelToken? cancelToken,
  }) async {
    if (model.trim().isEmpty) {
      throw const AgentProtocolException('请先填写模型名称');
    }
    final headers = <String, dynamic>{
      if (apiKey?.trim().isNotEmpty == true)
        'authorization': 'Bearer ${apiKey!.trim()}',
    };
    try {
      final response = await _dio.post<ResponseBody>(
        endpoint.toString(),
        data: _body(
          input: input,
          tools: tools,
          stream: true,
          toolChoice: toolChoice,
          reasoning: reasoning,
        ),
        cancelToken: cancelToken,
        options: Options(responseType: ResponseType.stream, headers: headers),
      );
      final responseBody = response.data;
      if (responseBody == null) {
        throw const AgentProtocolException('Agent 返回了空响应');
      }
      final contentType = response.headers.value('content-type') ?? '';
      if (!contentType.toLowerCase().contains('text/event-stream')) {
        final body = await responseBody.stream
            .cast<List<int>>()
            .transform(utf8.decoder)
            .join()
            .timeout(_agentStreamIdleTimeout);
        return _parseJsonResponse(jsonDecode(body), onText);
      }
      return await _parseSse(
        responseBody.stream.timeout(_agentStreamIdleTimeout),
        onText,
      );
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) rethrow;
      final status = error.response?.statusCode;
      final detail = await _errorDetail(error.response?.data);
      throw AgentProtocolException(
        status == null
            ? 'Agent 网络请求失败，请检查网络或服务地址'
            : detail == null || detail.isEmpty
            ? 'Agent 服务返回 HTTP $status，请检查配置'
            : 'Agent 服务返回 HTTP $status：$detail',
      );
    } on FormatException {
      throw const AgentProtocolException('Agent 返回了无法解析的响应');
    } on TimeoutException {
      throw const AgentProtocolException('Agent 响应超时，请检查网络或稍后重试');
    }
  }

  /// 连接测试：发送一个强制调用无副作用探测工具的请求，
  /// 用于验证服务地址、密钥与 Responses API 工具调用兼容性。
  Future<void> testConnection() async {
    final host = endpoint.host.toLowerCase();
    final isDeepSeek = host == 'deepseek.com' || host.endsWith('.deepseek.com');
    final response = await send(
      input: const [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': '调用连接测试工具，不要输出其它内容'},
          ],
        },
      ],
      tools: const [
        {
          'type': 'function',
          'name': 'agent_connection_probe',
          'description': '连接测试用的无副作用工具。',
          'parameters': {
            'type': 'object',
            'properties': <String, dynamic>{},
            'required': <String>[],
            'additionalProperties': false,
          },
        },
      ],
      toolChoice: const {'type': 'function', 'name': 'agent_connection_probe'},
      // DeepSeek 默认处于思考模式，该模式下会拒绝指定名称的 tool_choice，
      // 而同一个函数工具在非思考模式下是可以用的。此探测仅校验连通性与
      // 工具调用兼容性，因此显式关闭思考。
      reasoning: isDeepSeek ? const {'effort': 'none'} : null,
    );
    if (response.toolCalls.isEmpty) {
      throw const AgentProtocolException('服务不兼容 Responses API 工具调用');
    }
  }

  /// 解析 SSE 流式响应：逐行累积文本增量与函数调用参数，
  /// 兼容"先 added 后 delta 拼装"和"done 事件一次性给出参数"两种厂商推送方式，
  /// 以 response.completed 作为会话结束标志；未收到完成事件视为流中断。
  Future<AgentResponse> _parseSse(
    Stream<List<int>> stream,
    void Function(String delta)? onText,
  ) async {
    final text = StringBuffer();
    final toolArgs = <String, StringBuffer>{};
    final toolNames = <String, String>{};
    final toolIds = <String, String>{};
    List<Map<String, dynamic>> outputItems = const [];
    var eventType = '';
    var completed = false;

    await for (final line
        in stream
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.startsWith('event:')) {
        eventType = line.substring(6).trim();
        continue;
      }
      if (!line.startsWith('data:')) continue;
      final raw = line.substring(5).trim();
      if (raw.isEmpty || raw == '[DONE]') continue;
      final value = jsonDecode(raw);
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final type = (data['type'] as String?) ?? eventType;
      if (type == 'error') {
        throw AgentProtocolException(
          'Agent 服务返回错误：${_safeDetail(data['message']?.toString() ?? '未知错误')}',
        );
      }
      if (type == 'response.failed' || type == 'response.incomplete') {
        _checkResponseStatus(data['response']);
        throw const AgentProtocolException('Agent 响应未完成，请重试');
      }
      if (type == 'response.output_text.delta') {
        final delta = data['delta'] as String? ?? '';
        if (delta.isNotEmpty) {
          text.write(delta);
          onText?.call(delta);
        }
      } else if (type == 'response.output_item.added') {
        final item = data['item'];
        if (item is Map && item['type'] == 'function_call') {
          final key = (item['id'] ?? data['item_id'])?.toString();
          if (key != null) {
            toolIds[key] = (item['call_id'] ?? key).toString();
            toolNames[key] = item['name']?.toString() ?? '';
            toolArgs.putIfAbsent(key, () => StringBuffer());
          }
        }
      } else if (type == 'response.function_call_arguments.delta') {
        final key = (data['item_id'] ?? data['call_id'])?.toString();
        if (key != null) {
          toolArgs
              .putIfAbsent(key, () => StringBuffer())
              .write(data['delta'] ?? '');
        }
      } else if (type == 'response.function_call_arguments.done') {
        final key = (data['item_id'] ?? data['call_id'])?.toString();
        if (key != null) {
          toolIds[key] = (data['call_id'] ?? toolIds[key] ?? key).toString();
          toolNames[key] = data['name']?.toString() ?? toolNames[key] ?? '';
          toolArgs[key] = StringBuffer(data['arguments']?.toString() ?? '');
        }
      } else if (type == 'response.completed') {
        completed = true;
        final response = data['response'];
        _checkResponseStatus(response);
        if (response is Map && response['output'] is List) {
          outputItems = [
            for (final item in response['output'])
              if (item is Map) Map<String, dynamic>.from(item),
          ];
        }
      }
    }

    if (!completed) {
      throw const AgentProtocolException('Agent 响应流中断，请重试');
    }

    final calls = <AgentToolCall>[];
    for (final item in outputItems) {
      if (item['type'] != 'function_call') continue;
      final id = (item['call_id'] ?? item['id'])?.toString() ?? '';
      final name = item['name']?.toString() ?? '';
      final arguments = _arguments(item['arguments']);
      if (id.isNotEmpty && name.isNotEmpty) {
        calls.add(AgentToolCall(callId: id, name: name, arguments: arguments));
      }
    }
    for (final entry in toolArgs.entries) {
      final callId = toolIds[entry.key] ?? entry.key;
      if (calls.any((call) => call.callId == callId)) continue;
      final name = toolNames[entry.key] ?? '';
      if (name.isEmpty) continue;
      calls.add(
        AgentToolCall(
          callId: callId,
          name: name,
          arguments: _arguments(entry.value.toString()),
        ),
      );
    }
    return AgentResponse(
      text: text.toString(),
      toolCalls: calls,
      outputItems: outputItems.isEmpty
          ? [
              for (final call in calls)
                {
                  'type': 'function_call',
                  'call_id': call.callId,
                  'name': call.name,
                  'arguments': jsonEncode(call.arguments),
                },
            ]
          : outputItems,
    );
  }

  /// 解析非流式的 JSON 响应，提取 output_text 与函数调用项，
  /// 并同步触发文本增量回调，保持与流式路径一致的行为。
  AgentResponse _parseJsonResponse(
    Object? raw,
    void Function(String delta)? onText,
  ) {
    if (raw is! Map) throw const FormatException('not an object');
    _checkResponseStatus(raw);
    final response = Map<String, dynamic>.from(raw);
    final output = response['output'];
    final text = StringBuffer();
    final calls = <AgentToolCall>[];
    final items = <Map<String, dynamic>>[];
    if (output is List) {
      for (final rawItem in output) {
        if (rawItem is! Map) continue;
        final item = Map<String, dynamic>.from(rawItem);
        items.add(item);
        if (item['type'] == 'function_call') {
          final id = (item['call_id'] ?? item['id'])?.toString() ?? '';
          final name = item['name']?.toString() ?? '';
          if (id.isNotEmpty && name.isNotEmpty) {
            calls.add(
              AgentToolCall(
                callId: id,
                name: name,
                arguments: _arguments(item['arguments']),
              ),
            );
          }
        }
        final content = item['content'];
        if (content is List) {
          for (final part in content) {
            if (part is Map && part['type'] == 'output_text') {
              final value = part['text']?.toString() ?? '';
              text.write(value);
              onText?.call(value);
            }
          }
        }
      }
    }
    if (text.isEmpty && response['output_text'] is String) {
      text.write(response['output_text']);
      onText?.call(response['output_text'] as String);
    }
    return AgentResponse(
      text: text.toString(),
      toolCalls: calls,
      outputItems: items,
    );
  }

  /// 将函数调用参数归一化为 Map；参数既可能是对象也可能是 JSON 字符串，
  /// 两者都无法解析时按格式错误抛出。
  Map<String, dynamic> _arguments(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String && value.trim().isNotEmpty) {
      final decoded = jsonDecode(value);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    throw const FormatException('invalid function arguments');
  }

  /// 尽力从错误响应体中提取可展示的诊断信息（流、字符串或 JSON 均尝试），
  /// 解析失败时回退为原始文本。
  Future<String?> _errorDetail(Object? value) async {
    try {
      Object? decoded = value;
      if (value is ResponseBody) {
        decoded = await value.stream
            .cast<List<int>>()
            .transform(utf8.decoder)
            .join();
      }
      if (decoded is String) {
        final text = decoded.trim();
        if (text.isEmpty) return null;
        try {
          decoded = jsonDecode(text);
        } catch (_) {
          return _safeDetail(text);
        }
      }
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        final error = map['error'];
        if (error is Map && error['message'] != null) {
          return _safeDetail(error['message'].toString());
        }
        if (map['message'] != null) {
          return _safeDetail(map['message'].toString());
        }
      }
    } catch (_) {
      // 响应体只是尽力而为的诊断信息，不能反过来掩盖原始的 HTTP 错误。
    }
    return null;
  }

  /// 检查响应对象中的 error/status 字段，把失败或截断（如达到输出上限）
  /// 转成对应的协议异常。
  void _checkResponseStatus(Object? value) {
    if (value is! Map) return;
    if (value['error'] case {'message': final String message}) {
      throw AgentProtocolException('Agent 服务返回错误：${_safeDetail(message)}');
    }
    if (value['status'] == 'failed') {
      throw const AgentProtocolException('Agent 服务生成响应失败，请重试');
    }
    if (value['status'] == 'incomplete') {
      final details = value['incomplete_details'];
      final reason = details is Map ? details['reason'] : null;
      throw AgentProtocolException(
        reason == 'max_output_tokens'
            ? 'Agent 响应达到输出长度上限，请缩短指令后重试'
            : 'Agent 响应未完成，请重试',
      );
    }
  }

  /// 清洗错误详情：隐藏 API Key 与 Bearer 令牌、压缩空白并截断超长文本，
  /// 避免密钥随错误消息泄漏到日志或界面。
  String _safeDetail(String value) {
    var sanitized = value;
    final key = apiKey?.trim();
    if (key != null && key.isNotEmpty) {
      sanitized = sanitized.replaceAll(key, '[已隐藏密钥]');
    }
    sanitized = sanitized.replaceAll(
      RegExp(r'Bearer\s+[^\s"<>]+', caseSensitive: false),
      'Bearer [已隐藏密钥]',
    );
    final normalized = sanitized.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.length <= 240
        ? normalized
        : '${normalized.substring(0, 237)}...';
  }

  /// 关闭底层 Dio 连接池，释放网络资源。
  void close() => _dio.close(force: true);
}
