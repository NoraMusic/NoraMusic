import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class _AiMsg {
  final bool me;
  final String name;
  String text;
  _AiMsg({required this.me, required this.name, required this.text});
}

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _sc = ScrollController();
  Timer? _typer;
  final List<_AiMsg> _msgs = [
    _AiMsg(me: false, name: 'Nova AI', text: '你好!想听什么风格的歌,或者聊聊最近喜欢的歌手?'),
  ];

  @override
  void dispose() {
    _typer?.cancel();
    _input.dispose();
    _sc.dispose();
    super.dispose();
  }

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sc.hasClients) _sc.jumpTo(_sc.position.maxScrollExtent);
    });
  }

  void _send([String? preset]) {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) {
      toast('请输入内容');
      return;
    }
    _input.clear();
    setState(() => _msgs.add(_AiMsg(me: true, name: '我', text: text)));
    _scrollBottom();
    final reply =
        '关于「$text」:这是演示回复。正式版接入大模型后,我会根据你的口味推荐歌曲并解释理由;所有实际操作都会先征得你确认。';
    final ai = _AiMsg(me: false, name: 'Nova AI', text: '');
    setState(() => _msgs.add(ai));
    _scrollBottom();
    _typer?.cancel();
    var i = 0;
    _typer = Timer.periodic(const Duration(milliseconds: 36), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      i += 2;
      setState(
        () => ai.text = reply.substring(0, i > reply.length ? reply.length : i),
      );
      _scrollBottom();
      if (i >= reply.length) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: Row(
            children: [
              IconBtn(
                icon: AppSvg(
                  '<path d="M15 6l-6 6 6 6"/>',
                  size: 18,
                  color: C.text,
                ),
                onTap: back,
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('AI 助手', style: ts(15, w: FontWeight.w700)),
                    const SizedBox(width: 7),
                    const AppBadge('开发中', kind: 'dev'),
                  ],
                ),
              ),
              IconBtn(
                icon: AppSvg(
                  '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1"/>',
                  size: 17,
                  color: C.text,
                ),
                onTap: () => go('assistant-settings'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _sc,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0x213B82F6), Color(0x1222D3EE)],
                  ),
                  borderRadius: BorderRadius.circular(kRadiusM),
                  border: Border.all(color: C.accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '我是你的音乐助手,可以回答音乐相关问题、解释推荐理由。当前为演示回复,真实模型准备中。',
                        style: ts(12.5, color: C.text2, height: 1.6),
                      ),
                    ),
                    Pressable(
                      onTap: () => go('assistant-tools'),
                      child: Text(
                        '能力边界 ›',
                        style: ts(12.5, w: FontWeight.w600, color: C.accent),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < _msgs.length; i++) _bubble(_msgs[i]),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final q in ['推荐类似晴天风格的歌', '今天适合听什么', '给我讲讲叶惠美这张专辑'])
                    _chip(q),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 178),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: C.surfaceBorder),
                  ),
                  child: TextField(
                    controller: _input,
                    onSubmitted: (_) => _send(),
                    style: ts(13.5),
                    cursorColor: C.accent,
                    decoration: InputDecoration(
                      hintText: '问点什么…',
                      hintStyle: ts(13.5, color: C.text2),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: () => _send(),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: C.accentGrad,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const AppSvg(
                    '<path d="M22 2L11 13M22 2l-7 20-4-9-9-4 20-7z"/>',
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(String q) {
    return Pressable(
      onTap: () => _send(q),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          q,
          style: ts(13, w: FontWeight.w600, color: C.text2),
        ),
      ),
    );
  }

  Widget _bubble(_AiMsg m) {
    final me = m.me;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: me ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!me) _avatar(false),
          if (!me) const SizedBox(width: 9),
          Flexible(
            child: Column(
              crossAxisAlignment: me
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
                  child: Text(m.name, style: ts(10.5, color: C.text2)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    gradient: me
                        ? C.accentGrad
                        : const LinearGradient(
                            colors: [Color(0x2622D3EE), Color(0x1A3B82F6)],
                          ),
                    borderRadius: me
                        ? const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(4),
                            bottomLeft: Radius.circular(16),
                            bottomRight: Radius.circular(16),
                          )
                        : const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            topRight: Radius.circular(16),
                            bottomLeft: Radius.circular(16),
                            bottomRight: Radius.circular(16),
                          ),
                    border: me
                        ? null
                        : Border.all(color: C.accent2.withValues(alpha: 0.28)),
                  ),
                  child: Text(
                    m.text,
                    style: ts(
                      13.5,
                      color: me ? Colors.white : C.text,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (me) const SizedBox(width: 9),
          if (me) _avatar(true),
        ],
      ),
    );
  }

  Widget _avatar(bool me) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        gradient: me
            ? const LinearGradient(
                colors: [Color(0xFF64748B), Color(0xFF334155)],
              )
            : C.accentGrad,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        me ? '我' : 'AI',
        style: ts(12, w: FontWeight.w700, color: Colors.white),
      ),
    );
  }
}
