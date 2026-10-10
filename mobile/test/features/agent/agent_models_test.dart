import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/agent/application/agent_responses_client.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';

void main() {
  test(
    'Agent is disabled by default and serializes only non-secret settings',
    () {
      const settings = AgentSettings();
      expect(settings.enabled, isFalse);
      expect(settings.isConfigured, isFalse);
      expect(settings.toJson(), isNot(contains('apiKey')));
    },
  );

  test('Agent settings tolerate invalid persisted documents', () {
    final settings = AgentSettings.fromJson({
      'version': 1,
      'enabled': true,
      'baseUrl': ' https://example.com/v1 ',
      'model': ' music-model ',
      'anchorX': 9,
      'anchorY': -1,
    });
    expect(settings.enabled, isTrue);
    expect(settings.baseUrl, 'https://example.com/v1');
    expect(settings.model, 'music-model');
    expect(settings.anchorX, 1);
    expect(settings.anchorY, 0);
  });

  test('speech provider selection is persisted without secrets', () {
    const settings = AgentSettings(
      asrProvider: AgentSpeechProvider.bailian,
      ttsProvider: AgentSpeechProvider.minimax,
    );
    final restored = AgentSettings.fromJson(settings.toJson());
    expect(restored.asrProvider, AgentSpeechProvider.bailian);
    expect(restored.ttsProvider, AgentSpeechProvider.minimax);
    expect(settings.toJson(), isNot(contains('apiKey')));
  });

  test('Responses endpoint appends the expected path', () {
    final client = AgentResponsesClient(
      baseUrl: 'https://example.com/v1/',
      model: 'test-model',
    );
    expect(client.endpoint.toString(), 'https://example.com/v1/responses');
    client.close();
  });
}
