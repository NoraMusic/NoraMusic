import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/features/profile/application/user_avatar_image.dart';
import 'package:noramusic/features/profile/application/user_avatar_presets.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_crop_page.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_widget.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 弹出头像选择与上传底部面板：支持内置头像、随机换一个、从相册上传与云端同步状态展示。
Future<void> showUserAvatarPickerSheet(BuildContext context) {
  return showNoraSheet<void>(
    context,
    title: '更换头像',
    child: const _UserAvatarPickerSheet(),
  );
}

class _UserAvatarPickerSheet extends ConsumerStatefulWidget {
  const _UserAvatarPickerSheet();

  @override
  ConsumerState<_UserAvatarPickerSheet> createState() =>
      _UserAvatarPickerSheetState();
}

class _UserAvatarPickerSheetState
    extends ConsumerState<_UserAvatarPickerSheet> {
  bool _pickingFile = false;
  String? _localPickError;

  Future<void> _pickAndUploadImage() async {
    if (_pickingFile) return;
    final cloud = ref.read(cloudRepositoryProvider);
    final account = (cloud.generation, cloud.partition);
    setState(() {
      _pickingFile = true;
      _localPickError = null;
    });
    try {
      final original = await pickUserAvatarImage();
      if (!mounted || original == null) return;
      if (account != (cloud.generation, cloud.partition)) return;
      final cropped = await showUserAvatarCropPage(context, original);
      if (!mounted || cropped == null) return;
      if (account != (cloud.generation, cloud.partition)) return;
      setState(() => _pickingFile = false);
      await ref
          .read(userAvatarProvider.notifier)
          .uploadAvatarImages(cropped: cropped, original: original);
    } on UserAvatarImageException catch (error) {
      if (mounted) setState(() => _localPickError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _localPickError = '未能读取所选图片，请重试');
      }
    } finally {
      if (mounted) {
        setState(() => _pickingFile = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final cardBorder = BorderSide(color: colors.hairline);
    final innerRadius = BorderRadius.circular(tokens.shape.md);
    final avatar = ref.watch(userAvatarProvider);
    final cloud = ref.watch(cloudRepositoryProvider);
    final notifier = ref.read(userAvatarProvider.notifier);
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final busy = avatar.busy || _pickingFile;
    final errorText = _localPickError ?? avatar.errorMessage;

    final statusMeta = userAvatarSyncStatus(
      avatar.syncState,
      tokens,
      loggedIn: cloud.loggedIn,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部预览卡片：大头像 + 当前名称 + 云同步状态
        Container(
          padding: EdgeInsets.all(space.md),
          decoration: BoxDecoration(
            color: colors.surfaceVariant.withValues(
              alpha: tokens.brightness == Brightness.dark ? 0.55 : 0.72,
            ),
            borderRadius: innerRadius,
            border: Border.fromBorderSide(cardBorder),
          ),
          child: Row(
            spacing: space.md,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  const UserAvatarWidget(size: 72),
                  if (busy)
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.36),
                      ),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      avatar.isCustom ? '自定义头像' : avatar.resolvedPreset.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.heading.copyWith(
                        fontSize: 16,
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: space.xs),
                    Semantics(
                      liveRegion: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: space.xs,
                        children: [
                          Icon(
                            statusMeta.icon,
                            size: tokens.heights.iconSm,
                            color: statusMeta.color,
                            applyTextScaling: false,
                          ),
                          Flexible(
                            child: Text(
                              statusMeta.label,
                              style: tokens.typo.caption.copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: space.md),

        // 操作按钮行：上传自定义头像 + 随机换一个
        Row(
          spacing: space.sm,
          children: [
            Expanded(
              flex: 3,
              child: NoraPrimaryButton(
                label: _pickingFile
                    ? '正在选图…'
                    : avatar.busy
                    ? '正在同步…'
                    : '上传头像',
                icon: Icons.photo_library_outlined,
                fullWidth: true,
                loading: busy,
                onPressed: busy ? null : _pickAndUploadImage,
              ),
            ),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          setState(() => _localPickError = null);
                          notifier.randomizePreset();
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: cardBorder,
                    shape: const StadiumBorder(),
                    padding: EdgeInsets.symmetric(horizontal: space.sm),
                  ),
                  icon: const Icon(Icons.shuffle_rounded, size: 18),
                  label: const Text(
                    '随机一个',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ],
        ),

        if (errorText != null) ...[
          SizedBox(height: space.sm),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: space.md,
              vertical: space.sm,
            ),
            decoration: BoxDecoration(
              color: colors.danger.withValues(alpha: 0.10),
              borderRadius: innerRadius,
              border: Border.all(color: colors.danger.withValues(alpha: 0.28)),
            ),
            child: Row(
              spacing: space.sm,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: colors.danger,
                  applyTextScaling: false,
                ),
                Expanded(
                  child: Text(
                    errorText,
                    style: tokens.typo.caption.copyWith(color: colors.danger),
                  ),
                ),
                if (cloud.loggedIn &&
                    (avatar.syncState == UserAvatarSyncState.pendingUpload ||
                        avatar.syncState == UserAvatarSyncState.error))
                  TextButton(
                    onPressed: busy ? null : notifier.retrySync,
                    style: TextButton.styleFrom(
                      minimumSize: Size.square(tokens.heights.touchTarget),
                      padding: EdgeInsets.symmetric(horizontal: space.sm),
                    ),
                    child: const Text('重试'),
                  ),
              ],
            ),
          ),
        ],

        SizedBox(height: space.lg),
        Text(
          '内置头像',
          style: tokens.typo.label.copyWith(
            color: colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: space.sm),

        // 内置头像网格（响应式列数，按系统文字缩放动态计算行高避免大字号溢出）
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 460 ? 6 : 4;
            final labelLineHeight =
                MediaQuery.textScalerOf(context).scale(11) * 1.45;
            final tileHeight = 57 + 5 + labelLineHeight + 10;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: kBuiltInUserAvatars.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: space.sm + 2,
                crossAxisSpacing: space.sm + 2,
                mainAxisExtent: tileHeight,
              ),
              itemBuilder: (context, index) {
                final preset = kBuiltInUserAvatars[index];
                final selected =
                    !avatar.isCustom && avatar.presetId == preset.id;
                return _PresetAvatarTile(
                  preset: preset,
                  selected: selected,
                  disabled: busy,
                  disableMotion: disableMotion,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _localPickError = null);
                    notifier.selectPreset(preset.id);
                  },
                );
              },
            );
          },
        ),
        SizedBox(height: space.sm),
      ],
    );
  }
}

class _PresetAvatarTile extends StatelessWidget {
  const _PresetAvatarTile({
    required this.preset,
    required this.selected,
    required this.disabled,
    required this.disableMotion,
    required this.onTap,
  });

  final UserAvatarPreset preset;
  final bool selected;
  final bool disabled;
  final bool disableMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final duration = disableMotion
        ? const Duration(milliseconds: 80)
        : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      selected: selected,
      enabled: !disabled,
      label: '${preset.label}${selected ? '，当前已选' : ''}',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: disabled ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? colors.accent : Colors.transparent,
                      width: 2.2,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipOval(
                        child: UserAvatarPresetGraphic(
                          preset: preset,
                          size: 48,
                        ),
                      ),
                      if (selected)
                        PositionedDirectional(
                          bottom: -1,
                          end: -1,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: colors.accent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colors.surface,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              size: 11,
                              color: Colors.white,
                              applyTextScaling: false,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  preset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: tokens.typo.caption.copyWith(
                    fontSize: 11,
                    color: selected ? colors.accent : colors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
