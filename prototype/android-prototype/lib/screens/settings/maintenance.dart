import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  List<String> _logs = [
    '[09-21 22:14] play: 歌曲地址解析超时(kw)·已自动换源 wy',
    '[09-20 18:02] net: 请求 ***.com 失败 · HTTP 502 · 已重试 2 次',
    '[09-18 08:40] lyric: 歌词接口返回为空 · 歌曲 ID 已脱敏',
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('维护与诊断'),
        const SectionTitle('错误日志'),
        const SizedBox(height: 10),
        RiseIn(
          index: 0,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('暂无日志', style: ts(12, color: C.text2)),
                  )
                else
                  for (var i = 0; i < _logs.length; i++)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 8,
                      ),
                      decoration: i == _logs.length - 1
                          ? null
                          : BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: C.surfaceBorder),
                              ),
                            ),
                      child: Text(
                        _logs[i],
                        style: monoTs(
                          11.5,
                          color: C.text2,
                        ).copyWith(height: 1.55),
                      ),
                    ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      _mini('导出(已脱敏)', () => toast('日志已导出(演示)')),
                      const SizedBox(width: 8),
                      _mini('清空日志', () {
                        setState(() => _logs = []);
                        toast('日志已清空');
                      }, danger: true),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '日志仅保留最近 30 天,自动脱敏 URL 查询参数与令牌。',
                    style: ts(11, color: C.text2),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('数据迁移'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '数据库迁移 v1.3 → v1.4',
                        style: ts(14, w: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 7),
                    const AppBadge('已完成', kind: 'ok'),
                  ],
                ),
                const SizedBox(height: 3),
                Text('用户数据完整保留 · 迁移耗时 0.8s', style: ts(12, color: C.text2)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('诊断信息'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              children: [
                _kv('版本', 'NovaMusic 1.4.2 (原型)', num: true),
                _kv('设备', 'Android 14 · arm64', num: true),
                _kv('来源状态', 'kw/kg/tx/wy/mg 正常 · 自定义源 2 个', num: true),
                _kv('播放引擎', 'Media3 / ExoPlayer'),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: AppButton(
                    '复制诊断信息',
                    ghost: true,
                    fontSize: 13,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    onTap: () => toast('诊断信息已复制(演示)'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kv(String k, String v, {bool num = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: ts(12.5, color: C.text2)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: num ? numTs(12.5) : ts(12.5),
            ),
          ),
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
}
