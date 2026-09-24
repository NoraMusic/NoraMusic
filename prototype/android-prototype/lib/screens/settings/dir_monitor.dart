import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class DirMonitorScreen extends StatefulWidget {
  const DirMonitorScreen({super.key});

  @override
  State<DirMonitorScreen> createState() => _DirMonitorScreenState();
}

class _DirMonitorScreenState extends State<DirMonitorScreen> {
  bool _auto = true;
  String _interval = '1 小时';
  final List<({String path, String meta})> _dirs = [
    (path: '/Music/Downloads', meta: '86 首 · 2 小时前更新'),
    (path: '/Music/HiRes', meta: '24 首 · 昨天更新'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('目录监听', trailing: const AppBadge('开发中', kind: 'dev')),
        RiseIn(
          index: 0,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('自动监听目录变化', style: ts(14.5, w: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          '目录内新增/删除音频时更新曲库',
                          style: ts(11.5, color: C.text2),
                        ),
                      ],
                    ),
                  ),
                  AppSwitch(
                    value: _auto,
                    onChanged: (v) {
                      setState(() => _auto = v);
                      toast('目录监听 ${v ? "已开启" : "已关闭"}');
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('被监听的目录'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < _dirs.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: i == _dirs.length - 1
                        ? null
                        : BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: C.surfaceBorder),
                            ),
                          ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _dirs[i].path,
                                style: numTs(13, w: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _dirs[i].meta,
                                style: numTs(11.5, color: C.text2),
                              ),
                            ],
                          ),
                        ),
                        Pressable(
                          onTap: () {
                            toast('已移除监听:${_dirs[i].path}');
                            setState(() => _dirs.removeAt(i));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: C.surface2,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '移除',
                              style: ts(
                                11,
                                w: FontWeight.w700,
                                color: C.danger,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: AppButton(
            '+ 添加目录',
            ghost: true,
            fontSize: 13,
            padding: const EdgeInsets.symmetric(vertical: 10),
            onTap: () => toast('添加目录为演示功能'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('重扫间隔'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: Wrap(
            spacing: 8,
            children: [
              for (final s in ['15 分钟', '1 小时', '手动']) _chip(s),
            ],
          ),
        ),
        const SizedBox(height: 18),
        RiseIn(
          index: 3,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: C.ok.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(kRadiusS),
              border: Border.all(color: C.ok.withValues(alpha: 0.25)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: AppSvg(
                    '<path d="M3 7a2 2 0 0 1 2-2h4l2 3h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z"/>',
                    size: 15,
                    color: C.ok,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '目录变化时自动更新本地曲库,不会上传任何文件信息;删除的音频仅从曲库移除,不影响原文件。',
                    style: ts(11.5, color: C.text2, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(String s) {
    final active = _interval == s;
    return Pressable(
      onTap: () => setState(() => _interval = s),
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
          s,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? Colors.white : C.text2,
          ),
        ),
      ),
    );
  }
}
