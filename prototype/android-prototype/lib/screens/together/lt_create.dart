import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import 'd_widgets.dart';

class LtCreateScreen extends StatefulWidget {
  const LtCreateScreen({super.key});

  @override
  State<LtCreateScreen> createState() => _LtCreateScreenState();
}

class _LtCreateScreenState extends State<LtCreateScreen> {
  String _type = 'duo';
  final _name = TextEditingController();
  late String _code = appState.newRoomCode();
  bool _creating = false;
  bool _needApproval = false;
  bool _allowInvite = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _refreshCode() {
    if (_creating) return;
    setState(() => _code = appState.newRoomCode());
    toast('已更换为新口令');
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      toast('请输入房间名称');
      return;
    }
    if (_creating) return;
    final room = RoomSession(
      name: _name.text.trim(),
      code: _code,
      type: _type,
      needApproval: _type == 'duo' ? false : _needApproval,
      allowInvite: _allowInvite,
    );
    setState(() => _creating = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _creating = false);
    appState.enterRoom(room);
    toast('房间已创建');
    go('lt-room');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('创建房间'),
        const SectionTitle('房间类型'),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _typeCard(
                  type: 'duo',
                  grad: const [Color(0xFFF472B6), Color(0xFFEF4444)],
                  icon: '<path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>',
                  filled: true,
                  name: '双人亲密房',
                  desc: '亲密共享,双方均可控制播放,点歌无需审批。',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _typeCard(
                  type: 'multi',
                  grad: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  icon: '<path d="M17 21v-2a4 4 0 0 0-4-4H7a4 4 0 0 0-4 4v2"/><circle cx="10" cy="7" r="4"/><path d="M21 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
                  name: '多人房',
                  desc: '2-50 人,房主 / 管理员 / 成员三级权限,默认点歌需审批。',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('房间名称'),
        const SizedBox(height: 12),
        AccField(
          icon: const AppSvg(
            '<path d="M17 3l4 4L8 20l-5 1 1-5L17 3z"/>',
            size: 16,
          ),
          controller: _name,
          hint: '给房间起个名字(1-30 字)',
          maxLength: 30,
          margin: EdgeInsets.zero,
          onChanged: (_) => setState(() {}),
          trailing: Text(
            '${_name.text.length}/30',
            style: numTs(11, color: C.text2),
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('房间口令'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(kRadiusM),
            border: Border.all(color: C.surfaceBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShaderMask(
                      shaderCallback: (r) => C.accentGrad.createShader(r),
                      child: Row(
                        children: [
                          for (var i = 0; i < _code.length; i++) ...[
                            if (i > 0) const SizedBox(width: 11),
                            Text(
                              _code[i],
                              style: numTs(
                                26,
                                w: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '好友凭 6 位口令加入房间,24 小时内有效',
                      style: ts(11, color: C.text2),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: _refreshCode,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: C.surface2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: AppSvg(
                    '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
                    size: 16,
                    color: C.text2,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('权限'),
        const SizedBox(height: 12),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              DspRow(
                title: '点歌需审批',
                desc: '成员点歌后需房主或管理员通过',
                trailing: AppSwitch(
                  value: _needApproval,
                  onChanged: (v) {
                    if (_type == 'duo') {
                      toast('双人房点歌无需审批');
                      return;
                    }
                    setState(() => _needApproval = v);
                  },
                ),
              ),
              DspRow(
                title: '允许成员邀请',
                desc: '成员可将口令分享给其他好友',
                trailing: AppSwitch(
                  value: _allowInvite,
                  onChanged: (v) => setState(() => _allowInvite = v),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Pressable(
            onTap: _create,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                gradient: C.accentGrad,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_creating) ...[
                    const BtnSpinner(),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    _creating ? '创建中…' : '创建房间',
                    style: ts(15, w: FontWeight.w700, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '创建后可通过口令 / 链接 / 深链邀请好友',
            textAlign: TextAlign.center,
            style: ts(11.5, color: C.text2),
          ),
        ),
      ],
    );
  }

  Widget _typeCard({
    required String type,
    required List<Color> grad,
    required String icon,
    required String name,
    required String desc,
    bool filled = false,
  }) {
    final active = _type == type;
    return Pressable(
      onTap: () {
        if (_creating) return;
        setState(() {
          _type = type;
          _needApproval = type == 'multi';
        });
        toast(type == 'duo' ? '双人亲密房:双方均可控制' : '多人房:2-50 人,三级权限');
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    C.accent.withValues(alpha: 0.12),
                    C.accent2.withValues(alpha: 0.05),
                  ],
                )
              : null,
          color: active ? null : C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(
            color: active ? C.accent : C.surfaceBorder,
            width: 1.5,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: grad,
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: AppSvg(
                icon,
                size: 18,
                color: Colors.white,
                filled: filled,
              ),
            ),
            Text(name, style: ts(14.5, w: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(desc, style: ts(11, color: C.text2, height: 1.55)),
          ],
        ),
      ),
    );
  }
}
