import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/theme_manager.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/application/about_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

class ThemeSettingsPage extends ConsumerStatefulWidget {
  const ThemeSettingsPage({super.key});
  @override
  ConsumerState<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

class _ThemeSettingsPageState extends ConsumerState<ThemeSettingsPage> {
  bool retrying = false;
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final mode = ref.watch(themeModeProvider);
    final palette = ref.watch(currentThemeConfigProvider);
    final settings = ref.watch(settingsProvider);
    final persistence = ref.watch(libraryPersistenceProvider);
    return SubPageScaffold(
      key: const ValueKey('route-themeSettings'),
      title: '主题设置',
      child: Material(type: MaterialType.transparency, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Heading('主题模式'),
          LayoutBuilder(
            builder: (context, constraints) => SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('浅色'),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('深色'),
                ),
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('系统'),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (value) =>
                  ref.read(themeModeProvider.notifier).setMode(value.single),
            ),
          ),
          const SizedBox(height: 28),
          const _Heading('主题配色'),
          Wrap(
            spacing: 14,
            runSpacing: 16,
            children: [
              for (final preset in NoraThemePresets.all)
                Semantics(
                  selected: preset.id == palette.id,
                  button: true,
                  label: preset.name,
                  child: Tooltip(
                    message: preset.name,
                    child: InkWell(
                      key: ValueKey('palette-${preset.id}'),
                      borderRadius: NoraRadii.small,
                      onTap: () => ref
                          .read(themeManagerProvider.notifier)
                          .switchTheme(preset.id),
                      child: SizedBox(
                        width: 80,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Column(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      preset.colors.primary.first,
                                      preset.colors.secondary.first,
                                    ],
                                  ),
                                  border: Border.all(
                                    color: preset.id == palette.id
                                        ? ext.textPrimary
                                        : ext.border,
                                    width: 2,
                                  ),
                                ),
                                child: preset.id == palette.id
                                    ? const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        shadows: [
                                          Shadow(
                                            blurRadius: 3,
                                            color: Colors.black,
                                          ),
                                        ],
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                preset.name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: ext.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('背景光效'),
            value: settings.ambientEffects,
            onChanged: ref.read(settingsProvider.notifier).setAmbientEffects,
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              final confirmed = await showNoraConfirmDialog(
                context,
                title: '恢复默认外观？',
                message: '配色恢复 Nora 蓝，使用深色模式并开启背景光效。',
              );
              if (confirmed != true || !mounted) return;
              ref.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
              ref.read(settingsProvider.notifier).setAmbientEffects(true);
              await ref.read(themeManagerProvider.notifier).resetToDefault();
            },
            icon: const Icon(Icons.restore),
            label: const Text('恢复默认外观'),
          ),
          ValueListenableBuilder<String?>(
            valueListenable: persistence.error,
            builder: (context, error, _) => error == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(error, style: TextStyle(color: ext.error)),
                        TextButton.icon(
                          onPressed: retrying
                              ? null
                              : () async {
                                  setState(() => retrying = true);
                                  try {
                                    await persistence.retry();
                                  } catch (_) {
                                    // Keep the persistence error visible until retry succeeds.
                                  } finally {
                                    if (mounted) {
                                      setState(() => retrying = false);
                                    }
                                  }
                                },
                          icon: const Icon(Icons.refresh),
                          label: const Text('重试保存'),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      )),
    );
  }
}

class AboutPage extends ConsumerStatefulWidget {
  const AboutPage({super.key});
  @override
  ConsumerState<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<AboutPage> {
  ServiceCall? active;
  String? error;
  @override
  void dispose() {
    active?.cancel();
    super.dispose();
  }

  Future<void> open(bool feedback) async {
    if (active != null) return;
    final call = ServiceCall(timeout: const Duration(seconds: 5));
    setState(() {
      active = call;
      error = null;
    });
    try {
      await ref.read(aboutRepositoryProvider).openProject(feedback, call);
    } catch (_) {
      if (mounted) setState(() => error = '无法打开浏览器，请重试');
    } finally {
      call.finish();
      if (mounted) setState(() => active = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(appVersionProvider);
    final ext = NoraThemeExtension.of(context);
    return SubPageScaffold(
      key: const ValueKey('route-about'),
      title: '关于',
      child: Material(type: MaterialType.transparency, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
          Icon(Icons.music_note_rounded, size: 56, color: ext.accent),
          const SizedBox(height: 12),
          Text(
            'NoraMusic',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: ext.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          version.when(
            data: (info) => Text(
              'v${info.version} · 构建 ${info.buildNumber}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: ext.textSecondary),
            ),
            loading: () => const Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (_, _) => TextButton.icon(
              onPressed: () => ref.invalidate(appVersionProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('版本信息读取失败，重试'),
            ),
          ),
          const SizedBox(height: 30),
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: const Text('检查更新'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/update'),
          ),
          ListTile(
            leading: const Icon(Icons.code),
            title: const Text('项目地址'),
            subtitle: const Text('mynora-dot / NoraMusic'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: active == null ? () => open(false) : null,
          ),
          ListTile(
            leading: const Icon(Icons.feedback_outlined),
            title: const Text('意见反馈'),
            subtitle: const Text('GitHub Issues'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: active == null ? () => open(true) : null,
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('开源依赖许可证'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'NoraMusic',
              applicationVersion: version.value?.version,
            ),
          ),
          if (error != null) Text(error!, style: TextStyle(color: ext.error)),
        ],
      )),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}
