import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/mock_data.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';

class PlImportScreen extends StatefulWidget {
  const PlImportScreen({super.key});

  @override
  State<PlImportScreen> createState() => _PlImportScreenState();
}

class _PlImportScreenState extends State<PlImportScreen> {
  final TextEditingController _ctl = TextEditingController();
  String _src = 'kw';
  bool _loading = false;
  bool _showPreview = false;

  static const _sources = <String, _PlSrc>{
    'kw': _PlSrc('酷我', [
      ('数字 ID:', '123456789'),
      ('完整链接:', 'https://www.kuwo.cn/playlist_detail/123456789'),
      ('手机链接:', 'https://m.kuwo.cn/h5app/playlist/123456789'),
    ]),
    'kg': _PlSrc('酷狗', [
      ('数字 ID:', '123456789'),
      ('完整链接:', 'https://www.kugou.com/yy/special/single/123456789.html'),
      ('手机链接:', 'https://m.kugou.com/plist/list/123456789'),
    ]),
    'tx': _PlSrc('QQ音乐', [
      ('歌单 ID:', '123456789'),
      ('分享链接:', 'https://y.qq.com/n/ryqq/playlist/123456789'),
    ]),
    'wy': _PlSrc('网易云', [
      ('歌单 ID:', '123456789'),
      ('分享链接:', 'https://music.163.com/playlist?id=123456789'),
    ]),
    'mg': _PlSrc('咪咕', [
      ('歌单 ID:', '123456789'),
      ('分享链接:', 'https://music.migu.cn/v3/music/playlist/123456789'),
    ]),
    'soda': _PlSrc('汽水', [('分享链接:', '在汽水音乐 App 中打开歌单 → 分享 → 复制链接')]),
  };

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final t = data?.text?.trim() ?? '';
      if (t.isNotEmpty) {
        setState(() => _ctl.text = t);
        toast('已粘贴');
      } else {
        toast('剪贴板为空');
      }
    } catch (_) {
      toast('当前环境无法读取剪贴板,请手动粘贴');
    }
  }

  void _help() {
    showAppDialog(
      context,
      title: '如何获取歌单链接',
      message: '在对应平台的 App 或网页中打开歌单,通过「分享 → 复制链接」获得分享链接;也可以直接复制浏览器地址栏的链接,或输入歌单页面的纯数字 ID。',
    );
  }

  void _parse() {
    if (_ctl.text.trim().isEmpty) {
      toast('请先粘贴分享链接或输入歌单 ID');
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _showPreview = true;
      });
      toast('解析成功(演示结果)');
    });
  }

  void _import() {
    toast('已导入到我的歌单(演示)');
    setState(() {
      _showPreview = false;
      _ctl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cur = _sources[_src]!;
    final pl = PLAYLISTS.first;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          child: Text('导入歌单', style: ts(26, w: FontWeight.w800)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 18),
          child: Text('选择来源平台,并填写歌单链接或 ID', style: ts(13, color: C.text2)),
        ),
        RiseIn(
          index: 0,
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.2,
            children: [
              for (final e in _sources.entries)
                _SrcCard(
                  name: e.value.name,
                  code: e.key,
                  active: _src == e.key,
                  onTap: () => setState(() => _src = e.key),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 22, 2, 12),
          child: Text('歌单链接 / ID', style: ts(16, w: FontWeight.w700)),
        ),
        RiseIn(
          index: 1,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: C.surfaceBorder, width: 1.5),
            ),
            child: Row(
              children: [
                AppSvg(
                  '<path d="M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7"/><path d="M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"/>',
                  size: 17,
                  color: C.text2,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    style: ts(13),
                    decoration: InputDecoration.collapsed(
                      hintText: '粘贴分享链接或输入歌单 ID',
                      hintStyle: ts(13, color: C.text2),
                    ),
                  ),
                ),
                Pressable(
                  onTap: _paste,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: C.surface2,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: C.surfaceBorder),
                    ),
                    child: Text('粘贴', style: ts(13, w: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        RiseIn(
          index: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${cur.name}支持的输入格式', style: ts(13.5, w: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final f in cur.fmt)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          if (f.$1.isNotEmpty)
                            TextSpan(
                              text: f.$1,
                              style: ts(12, w: FontWeight.w600),
                            ),
                          TextSpan(
                            text: ' ${f.$2}',
                            style: ts(12, color: C.text2),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Pressable(
          onTap: _help,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSvg(
                  '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.3a2.6 2.6 0 1 1 3.9 2.2c-.8.5-1.4 1-1.4 2"/><circle cx="12" cy="17.2" r=".6" fill="currentColor"/>',
                  size: 15,
                  color: C.text2,
                ),
                const SizedBox(width: 6),
                Text('如何获取歌单链接?', style: ts(12.5, color: C.text2)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: Pressable(
            onTap: _parse,
            child: Opacity(
              opacity: _loading ? 0.75 : 1,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  gradient: C.accentGrad,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: C.accent.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_loading) ...[
                      SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: const AlwaysStoppedAnimation(
                            Colors.white,
                          ),
                          backgroundColor: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      _loading ? '解析中…' : '解析歌单',
                      style: ts(14, w: FontWeight.w600, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_showPreview)
          CardBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CoverArt(
                      colors: pl.cover,
                      title: pl.name,
                      asset: pl.coverAsset,
                      size: 56,
                      fontSize: 21,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pl.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(15, w: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${pl.count > 0 ? pl.count : 12} 首 · 来源:${cur.name} · 跨平台匹配(演示)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: numTs(12, color: C.text2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AppButton(
                  '导入到我的歌单',
                  fontSize: 13,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  onTap: _import,
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppSvg(
                '<rect x="4" y="10" width="16" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/>',
                size: 13,
                color: C.text2,
              ),
              const SizedBox(width: 6),
              Text('仅用于读取公开歌单信息,不保存你的账号密码', style: ts(11.5, color: C.text2)),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlSrc {
  final String name;
  final List<(String, String)> fmt;
  const _PlSrc(this.name, this.fmt);
}

class _SrcCard extends StatelessWidget {
  final String name;
  final String code;
  final bool active;
  final VoidCallback onTap;
  const _SrcCard({
    required this.name,
    required this.code,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: active ? C.surface2 : C.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? C.accent : C.surfaceBorder,
            width: 1.5,
          ),
        ),
        child: Stack(
          children: [
            Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _logo,
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: ts(12, w: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            if (active)
              Positioned(
                top: 6,
                right: 6,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: C.accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const AppSvg(
                  '<path d="M4 12.5l5 5L20 6.5"/>',
                  size: 10,
                  color: Colors.white,
                  strokeWidth: 4,
                ),
              ),
            ),
        ],
          ),
        ),
      );
  }

  Widget get _logo {
    switch (code) {
      case 'kw':
      case 'kg':
        final isKw = code == 'kw';
        return _brandMark(
          isKw ? '#FFD100' : '#2E6BE6',
          Text(
            'K',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: isKw ? const Color(0xFFE62117) : Colors.white,
              decoration: TextDecoration.none,
              height: 1,
            ),
          ),
        );
      case 'tx':
        return _brandMark(
          '#31C27C',
          const AppSvg(
            '<path d="M12.5 7.5v9a3.4 3.4 0 1 0 2 3.1V12h3.5v-2.7h-3.5V8z" fill="#FFEB3B"/>',
            viewBox: '0 0 30 30',
            size: 26,
          ),
        );
      case 'wy':
        return _brandMark(
          '#EC4141',
          const AppSvg(
            '<path d="M8.5 17.5a6.5 6.5 0 0 1 13 0" stroke="#fff" stroke-width="1.7" fill="none" stroke-linecap="round"/><path d="M11.5 17.5a3.5 3.5 0 0 1 7 0" stroke="#fff" stroke-width="1.7" fill="none" stroke-linecap="round"/><circle cx="15" cy="18.4" r="1.4" fill="#fff"/>',
            viewBox: '0 0 30 30',
            size: 26,
          ),
        );
      case 'mg':
        return _brandMark(
          '#E60026',
          const AppSvg(
            '<path d="M12.6 8.5v8.2a3.1 3.1 0 1 0 2 2.8V13h3.4v-2.3h-3.4V8.6z" fill="#fff"/>',
            viewBox: '0 0 30 30',
            size: 26,
          ),
        );
      default:
        return _brandMark(
          '#121216',
          const AppSvg(
            '<rect x="7.5" y="12" width="2.6" height="7" rx="1.3" fill="#2EE6A8"/><rect x="11.7" y="9" width="2.6" height="10" rx="1.3" fill="#22D3EE"/><rect x="15.9" y="12.5" width="2.6" height="6.5" rx="1.3" fill="#5B8CFF"/><rect x="20.1" y="10.5" width="2.6" height="8.5" rx="1.3" fill="#2EE6A8"/>',
            viewBox: '0 0 30 30',
            size: 26,
          ),
        );
    }
  }

  Widget _brandMark(String bg, Widget mark) {
    return SizedBox(
      width: 26,
      height: 26,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AppSvg(
            '<circle cx="15" cy="15" r="13.5" fill="$bg"/>',
            viewBox: '0 0 30 30',
            size: 26,
          ),
          mark,
        ],
      ),
    );
  }
}
