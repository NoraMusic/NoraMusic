import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  final _fmt = TextEditingController(text: '%t - %s');
  bool _autoCache = true;
  bool _tagBasic = true;
  bool _tagCover = true;
  bool _tagLyric = true;
  bool _tagLrcFile = false;
  String _limit = '1GB';
  String _lrcFmt = '逐字歌词';

  static const _tokVal = {
    '%t': '半岛铁盒',
    '%s': '周杰伦',
    '%a': '八度空间',
    '%u': '酷我',
    '%q': '无损',
    '%d': '2026-09-24',
  };

  @override
  void dispose() {
    _fmt.dispose();
    super.dispose();
  }

  String get _preview {
    var s = _fmt.text;
    _tokVal.forEach((k, v) => s = s.replaceAll(k, v));
    return s;
  }

  String get _tagSum {
    final parts = <String>[
      if (_tagBasic) '基础信息',
      if (_tagCover) '封面',
      if (_tagLyric) '歌词',
      if (_tagLrcFile) '独立LRC',
    ];
    return '当前配置:${parts.isEmpty ? "无" : parts.join("、")}';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('存储与缓存'),
        RiseIn(
          index: 0,
          child: CardBox(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('已用空间', style: ts(13.5, w: FontWeight.w600)),
                    ShaderMask(
                      shaderCallback: (r) => C.accentGrad.createShader(r),
                      child: Text(
                        '2.1 GB',
                        style: numTs(
                          20,
                          w: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        Expanded(flex: 57, child: Container(color: C.accent)),
                        Expanded(flex: 38, child: Container(color: C.accent2)),
                        Expanded(flex: 5, child: Container(color: C.text2)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _legend(C.accent, '歌曲缓存', '1.2GB'),
                    _legend(C.accent2, '下载', '832MB'),
                    _legend(C.text2, '其他', '96MB'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SectionTitle('存储目录', trailing: const AppBadge('开发中', kind: 'dev')),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: _dirCard(
            '缓存目录',
            '486 MB',
            '用于存储歌曲缓存文件,提高播放速度',
            '/storage/emulated/0/Android/data/com.nova.music/cache',
          ),
        ),
        RiseIn(
          index: 2,
          child: _dirCard(
            '下载目录',
            '832 MB',
            '用于存储下载的音乐文件,通过系统 SAF 授权访问',
            '/storage/emulated/0/Music/NovaMusic',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  '重置为默认',
                  ghost: true,
                  onTap: () => toast('已重置为默认目录'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: AppButton('保存设置', onTap: () => toast('存储设置已保存'))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SectionTitle('缓存策略'),
        const SizedBox(height: 10),
        RiseIn(
          index: 3,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _toggleRow(
                  '自动缓存音乐',
                  '播放时自动读取/写入缓存,加速后续播放',
                  _autoCache,
                  (v) => setState(() => _autoCache = v),
                  false,
                ),
                _actionRow(
                  '本地歌曲缓存',
                  '486 MB · 132 个文件',
                  '清除本地缓存',
                  true,
                  () => toast('已清除本地缓存'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('缓存上限'),
        const SizedBox(height: 10),
        RiseIn(
          index: 4,
          child: Wrap(
            spacing: 8,
            children: [
              for (final s in ['512MB', '1GB', '2GB', '4GB'])
                _chip(s, _limit == s, () => setState(() => _limit = s)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('分项清理'),
        const SizedBox(height: 10),
        RiseIn(
          index: 5,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _actionRow(
                  '图片缓存',
                  '128 MB',
                  '清理',
                  false,
                  () => toast('已清理图片缓存'),
                ),
                _actionRow(
                  '歌词缓存',
                  '12 MB',
                  '清理',
                  false,
                  () => toast('已清理歌词缓存'),
                ),
                _actionRow(
                  '播放链接缓存',
                  '36 MB',
                  '清理',
                  false,
                  () => toast('已清理播放链接缓存'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('下载文件名格式'),
        const SizedBox(height: 10),
        RiseIn(
          index: 6,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('选择下载歌曲时要保存的文件名格式', style: ts(11.5, color: C.text2)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _tok('%t', '歌曲名称'),
                    _tok('%s', '歌手'),
                    _tok('%a', '专辑'),
                    _tok('%u', '平台'),
                    _tok('%q', '音质'),
                    _tok('%d', '日期'),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: C.surfaceBorder, width: 1.5),
                  ),
                  child: TextField(
                    controller: _fmt,
                    onChanged: (_) => setState(() {}),
                    style: monoTs(13),
                    cursorColor: C.accent,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('预览:', style: ts(11.5, color: C.text2)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _preview,
                        style: ts(11.5, color: C.text),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('下载标签写入'),
        const SizedBox(height: 10),
        RiseIn(
          index: 7,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _toggleRow(
                  '基础信息',
                  '包括歌曲标题、艺术家、专辑名称等基本信息',
                  _tagBasic,
                  (v) => setState(() => _tagBasic = v),
                  false,
                ),
                _toggleRow(
                  '封面',
                  '将专辑封面嵌入到音频文件中',
                  _tagCover,
                  (v) => setState(() => _tagCover = v),
                  false,
                ),
                _toggleRow(
                  '歌词信息',
                  '将歌词信息写入音频文件的元信息中',
                  _tagLyric,
                  (v) => setState(() => _tagLyric = v),
                  false,
                ),
                _toggleRow(
                  '单独下载歌词文件',
                  '在下载歌曲的同时,在相同目录下保存一个独立的 LRC 歌词文件',
                  _tagLrcFile,
                  (v) => setState(() => _tagLrcFile = v),
                  false,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          _chip(
                            '标准LRC歌词',
                            _lrcFmt == '标准LRC歌词',
                            () => setState(() => _lrcFmt = '标准LRC歌词'),
                          ),
                          _chip(
                            '逐字歌词',
                            _lrcFmt == '逐字歌词',
                            () => setState(() => _lrcFmt = '逐字歌词'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Text('选择写入或下载的歌词格式', style: ts(11.5, color: C.text2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
          child: Text(_tagSum, style: ts(11.5, color: C.text2)),
        ),
      ],
    );
  }

  Widget _legend(Color c, String label, String val) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text('$label ', style: ts(11, color: C.text2)),
        Text(val, style: numTs(11, color: C.text2)),
      ],
    );
  }

  Widget _dirCard(String title, String size, String sub, String path) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: ts(14, w: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: C.surface2,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  size,
                  style: numTs(11, w: FontWeight.w700, color: C.text2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(sub, style: ts(11.5, color: C.text2)),
          const SizedBox(height: 9),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: Text(
              path,
              style: monoTs(11.5, color: C.text2),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _mini('选择目录', () => toast('选择目录为演示功能')),
              const SizedBox(width: 8),
              _mini('打开目录', () => toast('打开目录为演示功能')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _toggleRow(
    String t,
    String d,
    bool v,
    ValueChanged<bool> on,
    bool danger,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: ts(14.5, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(d, style: ts(11.5, color: C.text2, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AppSwitch(
            value: v,
            onChanged: (nv) {
              on(nv);
              toast('$t ${nv ? "已开启" : "已关闭"}');
            },
          ),
        ],
      ),
    );
  }

  Widget _actionRow(
    String t,
    String d,
    String btn,
    bool danger,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: ts(14.5, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(d, style: numTs(11.5, color: C.text2)),
              ],
            ),
          ),
          _mini(btn, onTap, danger: danger),
        ],
      ),
    );
  }

  Widget _mini(String label, VoidCallback onTap, {bool danger = false}) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: ts(11, w: FontWeight.w700, color: danger ? C.danger : C.text),
        ),
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active ? C.accentGrad : null,
          color: active ? null : C.surface2,
          borderRadius: BorderRadius.circular(999),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? Colors.white : C.text2,
          ),
        ),
      ),
    );
  }

  Widget _tok(String tok, String label) {
    return Pressable(
      onTap: () {
        _fmt.text = _fmt.text + tok;
        setState(() {});
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: C.surfaceBorder),
              ),
              child: Text(tok, style: numTs(10.5, w: FontWeight.w700)),
            ),
            const SizedBox(width: 6),
            Text(label, style: ts(11, color: C.text2)),
          ],
        ),
      ),
    );
  }
}
