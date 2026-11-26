import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('下载文件名格式'),
        PanelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (token, label) in const [
                    ('%t', '歌名'),
                    ('%s', '歌手'),
                    ('%a', '专辑'),
                    ('%u', '来源'),
                    ('%q', '音质'),
                    ('%d', '日期'),
                  ])
                    ActionChip(
                      label: Text('$token $label'),
                      onPressed: () {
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
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pattern,
                onChanged: _edit,
                decoration: InputDecoration(
                  hintText: '例如：%t - %s',
                  errorText: _error,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      preview == null
                          ? '预览不可用'
                          : '预览：$preview（扩展名以实际音频为准）',
                      style: TextStyle(
                        color: Theme.of(context).extension<NoraThemeTokens>()!.colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  NoraPrimaryButton(
                    label: '保存格式',
                    onPressed:
                        _error != null || _pattern.text == rules.namePattern
                        ? null
                        : () => save(rules.copyWith(namePattern: _pattern.text)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('下载标签写入'),
        PanelCard(
          child: Column(
            children: [
              ToggleRow(
                title: '基础信息',
                description: '歌曲标题、艺人与专辑',
                value: rules.basic,
                onChanged: (value) => save(rules.copyWith(basic: value)),
              ),
              ToggleRow(
                title: '封面',
                description: '将封面嵌入音频文件',
                value: rules.cover,
                onChanged: (value) => save(rules.copyWith(cover: value)),
              ),
              ToggleRow(
                title: '歌词信息',
                description: '将歌词写入音频标签',
                value: rules.lyrics,
                onChanged: (value) => save(rules.copyWith(lyrics: value)),
              ),
              ToggleRow(
                title: '单独下载歌词文件',
                description: '保存同名 LRC 文件',
                value: rules.separateLrc,
                onChanged: (value) => save(rules.copyWith(separateLrc: value)),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '歌词格式',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(
                      context,
                    ).extension<NoraThemeTokens>()!.colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ChipSelector(
                  options: const [
                    ('标准LRC歌词', '标准LRC歌词'),
                    ('逐字歌词', '逐字歌词'),
                  ],
                  selected: rules.lyricFormat,
                  onChanged: (value) =>
                      save(rules.copyWith(lyricFormat: value)),
                ),
              ),
              if (rules.lyricFormat == '逐字歌词')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '来源没有逐字歌词时，保存标准 LRC 歌词',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(
                          context,
                        ).extension<NoraThemeTokens>()!.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (state.saving) const LinearProgressIndicator(),
        if (state.error != null)
          TextButton.icon(
            onPressed: () => ref.read(downloadRulesProvider.notifier).retry(),
            icon: const Icon(Icons.refresh),
            label: Text(state.error!),
          ),
        const SizedBox(height: 18),
      ],
    );
  }
}
