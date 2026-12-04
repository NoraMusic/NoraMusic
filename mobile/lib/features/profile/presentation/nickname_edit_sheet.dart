import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 弹出修改昵称底部面板（仅登录后可用），提交后同步至云端并刷新本地账号缓存。
/// 返回同步后生效的昵称；用户取消则返回 null。
Future<String?> showNicknameEditSheet(BuildContext context) {
  return showNoraSheet<String>(
    context,
    title: '修改昵称',
    child: const _NicknameEditSheetBody(),
  );
}

class _NicknameEditSheetBody extends ConsumerStatefulWidget {
  const _NicknameEditSheetBody();

  @override
  ConsumerState<_NicknameEditSheetBody> createState() =>
      _NicknameEditSheetBodyState();
}

class _NicknameEditSheetBodyState
    extends ConsumerState<_NicknameEditSheetBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;
  late final String _openingNickname;
  ServiceCall? _activeCall;
  bool _saving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final cloud = ref.read(cloudRepositoryProvider);
    _openingNickname = cloud.displayName;
    _controller = TextEditingController(text: _openingNickname);
  }

  @override
  void dispose() {
    _activeCall?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _submitError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final cloud = ref.read(cloudRepositoryProvider);
    final trimmed = _controller.text.trim();
    if (trimmed == _openingNickname && cloud.displayName != _openingNickname) {
      Navigator.of(context, rootNavigator: true).pop(cloud.displayName);
      return;
    }

    final call = ServiceCall();
    _activeCall = call;
    setState(() => _saving = true);
    try {
      final account = await cloud.updateNickname(trimmed, call);
      call.check();
      if (!mounted) return;
      HapticFeedback.lightImpact();
      Navigator.of(
        context,
        rootNavigator: true,
      ).pop(CloudRepository.resolveAccountDisplayName(account));
    } on ServiceFailure catch (error) {
      if (!mounted || error.code == 'CANCELLED') return;
      final savedLocally =
          cloud.pendingNickname == trimmed &&
          (error.code == 'NETWORK_UNAVAILABLE' || error.code == 'TIMEOUT');
      setState(() {
        _submitError = savedLocally ? '昵称已保存本机，联网后可重试' : failureText(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitError = '保存失败，请稍后重试');
    } finally {
      call.finish();
      if (identical(_activeCall, call)) _activeCall = null;
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final cloud = ref.watch(cloudRepositoryProvider);

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final nickname = value.text.trim();
              final pending = cloud.pendingNickname == nickname && !_saving;
              final help = pending ? '昵称待同步，点「保存」重试' : '同步至云端，并在「一起听」房间展示';
              return TextFormField(
                key: const ValueKey('nickname-input'),
                controller: _controller,
                autofocus: true,
                enabled: !_saving,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                onChanged: (_) {
                  if (_submitError != null) {
                    setState(() => _submitError = null);
                  }
                },
                validator: (raw) =>
                    CloudRepository.validateNicknameInput(raw ?? ''),
                style: tokens.typo.body.copyWith(color: colors.textPrimary),
                decoration: InputDecoration(
                  labelText: '昵称',
                  hintText: '输入新昵称',
                  helperText: _submitError == null ? help : null,
                  helperMaxLines: 2,
                  counterText:
                      '${nickname.runes.length}/${CloudRepository.maxNicknameLength}',
                  filled: true,
                  fillColor: colors.surfaceVariant.withValues(alpha: 0.65),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(tokens.shape.md),
                    borderSide: BorderSide(color: colors.hairline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(tokens.shape.md),
                    borderSide: BorderSide(color: colors.hairline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(tokens.shape.md),
                    borderSide: BorderSide(color: colors.accent, width: 1.5),
                  ),
                  suffixIcon: value.text.isNotEmpty && !_saving
                      ? IconButton(
                          tooltip: '清空',
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: colors.textTertiary,
                          ),
                          onPressed: () {
                            _controller.clear();
                            if (_submitError != null) {
                              setState(() => _submitError = null);
                            }
                          },
                        )
                      : null,
                ),
              );
            },
          ),
          if (_submitError != null) ...[
            SizedBox(height: space.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: space.xs,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: colors.danger,
                ),
                Expanded(
                  child: Text(
                    _submitError!,
                    style: tokens.typo.caption.copyWith(color: colors.danger),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: space.lg),
          Row(
            spacing: space.sm,
            children: [
              Expanded(
                child: NoraSecondaryButton(
                  label: '取消',
                  fullWidth: true,
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context, rootNavigator: true).pop(),
                ),
              ),
              Expanded(
                child: NoraPrimaryButton(
                  key: const ValueKey('nickname-save-button'),
                  label: '保存',
                  fullWidth: true,
                  loading: _saving,
                  onPressed: _saving ? null : _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
