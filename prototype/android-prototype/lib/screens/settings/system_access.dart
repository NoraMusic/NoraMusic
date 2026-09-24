import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';

class SystemAccessScreen extends StatefulWidget {
  const SystemAccessScreen({super.key});

  @override
  State<SystemAccessScreen> createState() => _SystemAccessScreenState();
}

class _SystemAccessScreenState extends State<SystemAccessScreen> {
  bool _float = false;
  bool _store = false;
  bool _checking = false;

  void _open(String name, VoidCallback grant) {
    toast('跳转系统设置开启「$name」(演示)');
    grant();
  }

  void _check() {
    if (_checking) return;
    setState(() => _checking = true);
    Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() => _checking = false);
      toast('权限检测完成');
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('权限与后台运行'),
        RiseIn(
          index: 0,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                _permRow('通知', '播放控制通知与下载进度', granted: true),
                _permRow(
                  '悬浮窗',
                  '悬浮歌词需要该权限',
                  granted: _float,
                  onOpen: () =>
                      _open('悬浮窗', () => setState(() => _float = true)),
                ),
                _permRow('后台运行', '锁屏后持续播放与下载', granted: true),
                _permRow(
                  '存储',
                  '扫描本地音乐与保存下载',
                  granted: _store,
                  onOpen: () =>
                      _open('存储', () => setState(() => _store = true)),
                  last: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        RiseIn(
          index: 1,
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
                    '<path d="M13 2L4 14h6l-1 8 9-12h-6l1-8z"/>',
                    size: 15,
                    color: C.ok,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '建议将 NovaMusic 加入系统「电池优化白名单」,避免后台播放被系统中断。',
                    style: ts(12, color: C.text2, height: 1.55),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        RiseIn(
          index: 2,
          child: AppButton(
            _checking ? '检测中…' : '一键检测权限状态',
            icon: _checking ? const BtnSpinner(size: 15) : null,
            onTap: _check,
          ),
        ),
      ],
    );
  }

  Widget _permRow(
    String t,
    String d, {
    required bool granted,
    VoidCallback? onOpen,
    bool last = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: C.surfaceBorder)),
            ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: ts(14.5, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(d, style: ts(11.5, color: C.text2)),
              ],
            ),
          ),
          if (granted)
            const AppBadge('已授权', kind: 'ok')
          else
            Pressable(
              onTap: onOpen ?? () {},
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
                  '去开启',
                  style: ts(11, w: FontWeight.w700, color: C.warn),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
