import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/third_party_repository.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/features/cloud/presentation/action_page.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

enum ServiceSection { ai, aiSettings, recognition, cast }

class ServicePage extends ConsumerStatefulWidget {
  const ServicePage({super.key, required this.section});
  final ServiceSection section;
  @override
  ConsumerState<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends ActionPageState<ServicePage> {
  final address = TextEditingController();
  final key = TextEditingController();
  final model = TextEditingController();
  final prompt = TextEditingController();
  final media = TextEditingController();
  final messages = <Map<String, String>>[];
  bool consent = false;
  String recognitionPhase = 'idle';
  Map<String, dynamic>? recognition;
  List<CastDevice> devices = [];
  CastDevice? selectedDevice;
  late final ThirdPartyRepository thirdParty;
  late final CastRepository cast;
  String get kind =>
      widget.section == ServiceSection.recognition ? 'recognition' : 'ai';

  @override
  void initState() {
    super.initState();
    thirdParty = ref.read(thirdPartyProvider);
    cast = ref.read(castRepositoryProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.section == ServiceSection.cast) return;
      run((call) async {
        final config = await thirdParty.config(kind);
        call.check();
        if (widget.section == ServiceSection.ai) {
          final saved = await thirdParty.conversation();
          call.check();
          messages.addAll(saved);
        }
        if (config != null) {
          address.text = config.base.toString();
          key.text = config.key;
          model.text = config.model;
          consent = config.consent;
        }
      });
    });
  }

  @override
  void dispose() {
    for (final c in [address, key, model, prompt, media]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> send(ServiceCall call, {bool retry = false}) async {
    if (!retry) {
      final text = prompt.text.trim();
      if (text.isEmpty) return;
      messages.add({'role': 'user', 'content': text});
      prompt.clear();
    } else if (messages.isNotEmpty && messages.last['role'] == 'assistant') {
      messages.removeLast();
    }
    final request = messages.map((m) => Map<String, String>.from(m)).toList();
    final reply = {'role': 'assistant', 'content': ''};
    messages.add(reply);
    await for (final delta in thirdParty.chat(request, call)) {
      call.check();
      if (!mounted) return;
      setState(() => reply['content'] = '${reply['content']}$delta');
    }
    call.check();
    await thirdParty.saveConversation(messages, call);
  }

  Future<void> recognize(ServiceCall call, {required bool microphone}) async {
    if (microphone &&
        !await const SystemRepository().ensureMicrophonePermission()) {
      throw const ServiceFailure('PERMISSION_REQUIRED');
    }
    final config = await thirdParty.config('recognition');
    if (config == null) {
      throw const ServiceFailure('THIRD_PARTY_NOT_CONFIGURED');
    }
    if (!config.consent) throw const ServiceFailure('CONSENT_REQUIRED');
    call.check();
    Uint8List? bytes;
    setState(() {
      recognition = null;
      recognitionPhase = microphone ? '录音中' : '选择音频';
    });
    try {
      bytes = microphone
          ? await thirdParty.recordSample(call)
          : await thirdParty.pickAudio(call);
      call.check();
      if (bytes == null) return;
      setState(() => recognitionPhase = '识别中');
      final result = await thirdParty.recognize(bytes, call);
      call.check();
      setState(() {
        recognition = result;
        recognitionPhase = result == null ? '未找到匹配歌曲' : '识别完成';
      });
    } catch (_) {
      if (mounted) {
        setState(() => recognitionPhase = call.cancelled ? '已停止' : '识别未完成');
      }
      rethrow;
    } finally {
      bytes?.fillRange(0, bytes.length, 0);
    }
  }

  Widget button(
    String label,
    Future<void> Function(ServiceCall) fn,
    IconData icon,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: FilledButton.icon(
      onPressed: busy
          ? null
          : () => run(
              fn,
              timeout: Duration(
                seconds: widget.section == ServiceSection.recognition ? 20 : 60,
              ),
            ),
      icon: Icon(icon),
      label: Text(label),
    ),
  );
  List<Widget> configuration() => [
    serviceField(
      address,
      kind == 'ai' ? 'OpenAI 兼容 API 地址（含版本前缀）' : 'AudD 兼容识曲地址',
    ),
    serviceField(key, 'API Key', secret: true),
    if (kind == 'ai') serviceField(model, '模型'),
    if (kind == 'recognition')
      CheckboxListTile(
        value: consent,
        title: const Text('同意向此服务上传音频片段'),
        onChanged: busy ? null : (v) => setState(() => consent = v!),
      ),
    if (kind == 'ai')
      button('测试连接', (call) async {
        final config = ThirdPartyConfig(
          base: serviceBase(address.text),
          key: key.text,
          model: model.text,
        );
        await thirdParty
            .chat(
              [
                {'role': 'user', 'content': 'Reply OK.'},
              ],
              call,
              testConfig: config,
            )
            .drain<void>();
        call.check();
        message = '连接成功，尚未保存';
      }, Icons.network_check),
    button('保存配置', (call) async {
      final config = ThirdPartyConfig(
        base: serviceBase(address.text),
        key: key.text.trim(),
        model: model.text.trim(),
        consent: consent,
      );
      await thirdParty.save(kind, config);
      call.check();
      message = '配置已保存';
    }, Icons.save_outlined),
  ];

  @override
  Widget build(BuildContext context) => SubPageScaffold(
    title: switch (widget.section) {
      ServiceSection.ai => 'AI 助手',
      ServiceSection.aiSettings => 'AI 设置',
      ServiceSection.recognition => '听歌识曲',
      ServiceSection.cast => 'DLNA 投屏',
    },
    backFallback: '/profile',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        actionStatus(),
        if (widget.section == ServiceSection.ai) ...[
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'AI 设置',
              onPressed: () => context.push('/assistant/settings'),
              icon: const Icon(Icons.settings_outlined),
            ),
          ),
          for (final m in messages)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m['role'] == 'user' ? '你' : 'AI',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  SelectableText(m['content']!),
                ],
              ),
            ),
          serviceField(prompt, '消息', lines: 3),
          button('发送', (call) => send(call), Icons.send),
          if (message != null && messages.isNotEmpty)
            button('重试回复', (call) => send(call, retry: true), Icons.refresh),
        ],
        if (widget.section == ServiceSection.aiSettings) ...configuration(),
        if (widget.section == ServiceSection.recognition) ...[
          ExpansionTile(title: const Text('识曲服务设置'), children: configuration()),
          Text(recognitionPhase == 'idle' ? '尚未开始识别' : recognitionPhase),
          button(
            '麦克风识曲',
            (call) => recognize(call, microphone: true),
            Icons.mic,
          ),
          button(
            '文件识曲',
            (call) => recognize(call, microphone: false),
            Icons.audio_file_outlined,
          ),
          if (recognition != null) ...[
            Text(recognition!['title'] as String? ?? ''),
            Text(recognition!['artist'] as String? ?? ''),
            button('搜索匹配歌曲', (call) async {
              final query =
                  '${recognition!['title']} ${recognition!['artist']}';
              context.push(
                '/search?${Uri(queryParameters: {'q': query}).query}',
              );
            }, Icons.search),
          ],
        ],
        if (widget.section == ServiceSection.cast) ...[
          button('扫描设备', (call) async {
            final found = await cast.discover(call);
            call.check();
            setState(() {
              devices = found;
              selectedDevice = null;
            });
            message = found.isEmpty ? '未发现设备' : '发现 ${found.length} 台设备';
          }, Icons.radar),
          for (final device in devices)
            ListTile(
              title: Text(device.name),
              leading: Icon(
                selectedDevice == device
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              onTap: busy
                  ? null
                  : () => setState(() => selectedDevice = device),
            ),
          serviceField(media, '设备可访问的音频 URL'),
          button('投屏播放', (call) async {
            if (selectedDevice == null) {
              throw const ServiceFailure('SELECT_DEVICE');
            }
            if (!await confirm(
              '发送到投屏设备？',
              '将音频地址发送给 ${selectedDevice!.name}。',
            )) {
              return;
            }
            call.check();
            await cast.play(
              selectedDevice!,
              Uri.parse(media.text.trim()),
              call,
            );
            call.check();
            message = '投屏播放中';
          }, Icons.cast),
          Text('状态：${cast.state}'),
          Wrap(
            spacing: 8,
            children: [
              button('暂停', (call) => cast.pause(call), Icons.pause),
              button('继续', (call) => cast.resume(call), Icons.play_arrow),
              button('停止', (call) => cast.stop(call), Icons.stop),
            ],
          ),
        ],
      ],
    ),
  );
}
