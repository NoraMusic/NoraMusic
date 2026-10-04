import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class FontAppearancePage extends ConsumerStatefulWidget {
  const FontAppearancePage({super.key});

  @override
  ConsumerState<FontAppearancePage> createState() => _FontAppearancePageState();
}

class _FontAppearancePageState extends ConsumerState<FontAppearancePage> {
  List<ServerFontItem> _fonts = const [];
  String? _loadError;
  bool _loadingFonts = false;

  @override
  void initState() {
    super.initState();
    _loadFonts();
  }

  Future<void> _loadFonts() async {
    setState(() {
      _loadingFonts = true;
      _loadError = null;
    });
    try {
      final values = await ref
          .read(appearanceControllerProvider.notifier)
          .fetchServerFonts();
      if (mounted) setState(() => _fonts = values);
    } catch (_) {
      if (mounted) setState(() => _loadError = '服务器字体读取失败');
    } finally {
      if (mounted) setState(() => _loadingFonts = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);
    return SubPageScaffold(
      title: '字体设置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('字体来源'),
          const SizedBox(height: 10),
          PanelCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _radio(
                  context,
                  title: '跟随主题',
                  subtitle: '使用当前主题指定的字体',
                  value: AppearanceFontMode.theme,
                  groupValue: settings.fontMode,
                  onChanged: (value) => controller.setFontMode(value!),
                ),
                _radio(
                  context,
                  title: '自定义字体',
                  subtitle: settings.font?.name ?? '选择服务器字体或导入本地字体',
                  value: AppearanceFontMode.custom,
                  groupValue: settings.fontMode,
                  onChanged: (value) => controller.setFontMode(value!),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionTitle('服务器字体'),
          const SizedBox(height: 10),
          if (_loadingFonts)
            const LinearProgressIndicator(minHeight: 2)
          else if (_loadError != null)
            NoticeBar(
              kind: NoticeBarKind.warn,
              text: _loadError!,
              trailing: TextButton(
                onPressed: _loadFonts,
                child: const Text('重试'),
              ),
            )
          else if (_fonts.isEmpty)
            const PanelCard(child: Text('当前服务器还没有上传字体'))
          else
            PanelCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final font in _fonts)
                    ListTile(
                      title: Text(font.name),
                      subtitle: Text(
                        '${font.family} · ${font.format.toUpperCase()}',
                      ),
                      trailing: settings.font?.id == font.id
                          ? Icon(
                              Icons.check_circle,
                              color: tokens.colors.accent,
                            )
                          : const Icon(Icons.download_outlined),
                      onTap: settings.loading
                          ? null
                          : () => controller.selectServerFont(font),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          NoraSecondaryButton(
            onPressed: settings.loading ? null : controller.importLocalFont,
            icon: Icons.folder_open_outlined,
            label: '从本地导入 TTF / OTF',
            fullWidth: true,
          ),
          if (settings.loading) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (settings.error != null) ...[
            const SizedBox(height: 10),
            NoticeBar(kind: NoticeBarKind.warn, text: settings.error!),
          ],
        ],
      ),
    );
  }

  Widget _radio(
    BuildContext context, {
    required String title,
    required String subtitle,
    required AppearanceFontMode value,
    required AppearanceFontMode groupValue,
    required ValueChanged<AppearanceFontMode?> onChanged,
  }) => RadioListTile<AppearanceFontMode>(
    value: value,
    groupValue: groupValue,
    title: Text(title),
    subtitle: Text(subtitle),
    onChanged: onChanged,
  );
}

class PlaybackAppearancePage extends ConsumerWidget {
  const PlaybackAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);
    return SubPageScaffold(
      title: '播放模式',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('播放页外观'),
          const SizedBox(height: 10),
          PanelCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _modeTile(
                  '跟随主题',
                  '使用当前主题的播放器场景',
                  AppearancePlaybackMode.theme,
                  settings.playbackMode,
                  controller,
                ),
                _modeTile(
                  '沉浸模式',
                  '封面融入背景，歌词突出显示',
                  AppearancePlaybackMode.immersive,
                  settings.playbackMode,
                  controller,
                ),
                _modeTile(
                  '黑胶模式',
                  '使用黑胶唱片封面和旋转效果',
                  AppearancePlaybackMode.vinyl,
                  settings.playbackMode,
                  controller,
                ),
                _modeTile(
                  '封面渐变',
                  '清晰展示歌曲封面，边缘渐隐融入背景',
                  AppearancePlaybackMode.coverFocus,
                  settings.playbackMode,
                  controller,
                ),
                _modeTile(
                  '纯封面',
                  '播放页和歌词页使用清晰封面背景，无封面时跟随主题',
                  AppearancePlaybackMode.coverOnly,
                  settings.playbackMode,
                  controller,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeTile(
    String title,
    String subtitle,
    AppearancePlaybackMode value,
    AppearancePlaybackMode groupValue,
    AppearanceController controller,
  ) => RadioListTile<AppearancePlaybackMode>(
    value: value,
    groupValue: groupValue,
    title: Text(title),
    subtitle: Text(subtitle),
    onChanged: (next) {
      if (next != null) controller.setPlaybackMode(next);
    },
  );
}

class BackgroundAppearancePage extends ConsumerWidget {
  const BackgroundAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);
    final path = settings.backgroundPath;
    return SubPageScaffold(
      title: '背景图片',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('页面背景'),
          const SizedBox(height: 10),
          PanelCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                RadioListTile<AppearanceBackgroundMode>(
                  value: AppearanceBackgroundMode.theme,
                  groupValue: settings.backgroundMode,
                  title: const Text('跟随主题'),
                  subtitle: const Text('使用当前主题的背景图片'),
                  onChanged: (value) => controller.setBackgroundMode(value!),
                ),
                RadioListTile<AppearanceBackgroundMode>(
                  value: AppearanceBackgroundMode.custom,
                  groupValue: settings.backgroundMode,
                  title: const Text('自定义背景'),
                  subtitle: const Text('支持 JPG、JPEG 和动态 WebP'),
                  onChanged: (value) => controller.setBackgroundMode(value!),
                ),
              ],
            ),
          ),
          if (settings.backgroundMode == AppearanceBackgroundMode.custom &&
              path != null &&
              File(path).existsSync()) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: tokens.colors.surfaceVariant,
                    child: const Center(child: Text('背景图片无法预览')),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          NoraPrimaryButton(
            onPressed: controller.importBackground,
            icon: Icons.image_outlined,
            label: '选择背景图片',
            fullWidth: true,
          ),
          if (path != null) ...[
            const SizedBox(height: 8),
            NoraSecondaryButton(
              onPressed: controller.clearBackground,
              icon: Icons.delete_outline,
              label: '移除自定义背景',
              fullWidth: true,
            ),
          ],
          if (settings.error != null) ...[
            const SizedBox(height: 10),
            NoticeBar(kind: NoticeBarKind.warn, text: settings.error!),
          ],
        ],
      ),
    );
  }
}
