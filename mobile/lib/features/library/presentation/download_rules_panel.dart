import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// 下载规则设置面板：配置下载文件名格式与标签写入策略。
class DownloadRulesPanel extends ConsumerStatefulWidget {
  const DownloadRulesPanel({super.key});

  @override
  ConsumerState<DownloadRulesPanel> createState() => _DownloadRulesPanelState();
}

/// 面板状态：持有文件名格式输入框控制器与实时校验错误。
class _DownloadRulesPanelState extends ConsumerState<DownloadRulesPanel> {
  late final TextEditingController _pattern;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pattern = TextEditingController(
      text: ref.read(downloadRulesProvider).rules.namePattern,
    );
  }

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  // 每次输入即时校验格式串：非法时记录错误并禁用保存，合法时同步刷新预览。
  void _edit(String value) {
    setState(() {
      try {
        validateDownloadPattern(value);
        _error = null;
      } on FormatException catch (error) {
        _error = error.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(downloadRulesProvider);
    final rules = state.rules;
    final example = Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'example'),
      title: '半岛铁盒',
      artists: const [ArtistRef(name: '周杰伦')],
      album: const AlbumRef(title: '八度空间'),
      sourceLabel: 'kw',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final preview = _error == null
        ? renderDownloadName(
            _pattern.text,
            example,
            source: 'kw',
            quality: '320k',
            date: DateTime.now(),
          )
        : null;
    void save(DownloadRules value) =>
        ref.read(downloadRulesProvider.notifier).update(value);
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final isDirty = _pattern.text != rules.namePattern;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SettingsSectionHeader('下载文件名格式'),
        PanelCard(
          hoverable: false,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                children: [
                  for (final row in const [
                    [('%t', '歌名'), ('%s', '歌手'), ('%a', '专辑')],
                    [('%u', '来源'), ('%q', '音质'), ('%d', '日期')],
                  ]) ...[
                    if (row.first.$1 != '%t') const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final (i, (token, label)) in row.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: NoraGlassPillButton(
                              label: '$token $label',
                              fullWidth: true,
                              lite: true,
                              enableBlur: false,
                              height: 34,
                              padding: EdgeInsets.zero,
                              onTap: () {
                                final selection = _pattern.selection;
                                final index = selection.isValid
                                    ? selection.start
                                    : _pattern.text.length;
                                _pattern.value = TextEditingValue(
                                  text: _pattern.text.replaceRange(
                                    index,
                                    selection.isValid ? selection.end : index,
                                    token,
                                  ),
                                  selection: TextSelection.collapsed(
                                    offset: index + token.length,
                                  ),
                                );
                                _edit(_pattern.text);
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _error != null
                        ? tokens.colors.danger
                        : tokens.colors.hairline,
                    width: 0.8,
                  ),
                ),
                child: TextField(
                  controller: _pattern,
                  onChanged: _edit,
                  style: tokens.typo.body.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: '例如：%t - %s',
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      preview == null ? '格式无效' : '预览：$preview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  NoraGlassPillButton(
                    label: isDirty ? '保存格式' : '已保存',
                    selected: isDirty && _error == null,
                    lite: !isDirty,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    onTap: _error != null || !isDirty
                        ? null
                        : () =>
                              save(rules.copyWith(namePattern: _pattern.text)),
                  ),
                ],
              ),
            ],
          ),
        ),
        SettingsSectionHeader(isIOS ? '离线歌词' : '下载标签写入'),
        SettingsGroupCard(
          dividerIndent: 16,
          margin: EdgeInsets.zero,
          children: [
            if (isIOS)
              ToggleRow(
                title: '随歌曲保存歌词',
                value: rules.lyrics || rules.separateLrc,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onChanged: (value) =>
                    save(rules.copyWith(lyrics: value, separateLrc: false)),
              )
            else ...[
              ToggleRow(
                title: '基础信息',
                description: '歌曲标题、艺人与专辑',
                value: rules.basic,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onChanged: (value) => save(rules.copyWith(basic: value)),
              ),
              ToggleRow(
                title: '封面',
                description: '将封面嵌入音频文件',
                value: rules.cover,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onChanged: (value) => save(rules.copyWith(cover: value)),
              ),
              ToggleRow(
                title: '歌词信息',
                description: '将歌词写入音频标签',
                value: rules.lyrics,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onChanged: (value) => save(rules.copyWith(lyrics: value)),
              ),
              ToggleRow(
                title: '单独下载歌词文件',
                description: '保存同名 LRC 文件',
                value: rules.separateLrc,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onChanged: (value) => save(rules.copyWith(separateLrc: value)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '歌词格式',
                      style: tokens.typo.bodyStrong.copyWith(
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ChipSelector(
                      options: const [('标准LRC歌词', '标准LRC歌词'), ('逐字歌词', '逐字歌词')],
                      selected: rules.lyricFormat,
                      onChanged: (value) =>
                          save(rules.copyWith(lyricFormat: value)),
                    ),
                    if (rules.lyricFormat == '逐字歌词')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '来源没有逐字歌词时，保存标准 LRC 歌词',
                          style: tokens.typo.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
        if (state.saving) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(),
        ],
        if (state.error != null)
          TextButton.icon(
            onPressed: () => ref.read(downloadRulesProvider.notifier).retry(),
            icon: const Icon(Icons.refresh),
            label: Text(state.error!),
          ),
        const SizedBox(height: 14),
      ],
    );
  }
}
