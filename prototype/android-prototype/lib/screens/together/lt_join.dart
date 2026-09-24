import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/router.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import 'd_widgets.dart';

const _ltCode = '836254';

class LtJoinScreen extends StatefulWidget {
  const LtJoinScreen({super.key});

  @override
  State<LtJoinScreen> createState() => _LtJoinScreenState();
}

class _LtJoinScreenState extends State<LtJoinScreen> {
  final _ctrls = List.generate(6, (_) => TextEditingController());
  final _focus = List.generate(6, (_) => FocusNode());
  bool _showPreview = false;

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    super.dispose();
  }

  String get _code => _ctrls.map((c) => c.text).join();

  RoomSession? get _preview => appState.rooms[_code];

  void _onInput(int i, String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) {
      _ctrls[i].text = '';
    } else {
      _ctrls[i].text = d.characters.last;
      if (i < 5) _focus[i + 1].requestFocus();
    }
    _ctrls[i].selection = TextSelection.collapsed(
      offset: _ctrls[i].text.length,
    );
    _check();
  }

  void _check() {
    final code = _code;
    if (code.length < 6) {
      setState(() => _showPreview = false);
      return;
    }
    if (_preview != null) {
      setState(() => _showPreview = true);
      FocusScope.of(context).unfocus();
      toast('口令正确');
    } else {
      toast('口令错误或房间不存在');
      for (final c in _ctrls) {
        c.clear();
      }
      setState(() => _showPreview = false);
      _focus[0].requestFocus();
    }
  }

  void _fill() {
    for (var i = 0; i < 6; i++) {
      _ctrls[i].text = _ltCode[i];
    }
    _check();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('加入房间'),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            children: [
              Text('输入 6 位房间口令', style: ts(15, w: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('向房主索取口令,或让好友分享邀请链接', style: ts(12, color: C.text2)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _codeCell(i),
              ],
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 16),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: C.accent2.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(kRadiusS),
            border: Border.all(color: C.accent2.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              AppSvg(
                '<rect x="6" y="4" width="13" height="17" rx="2"/><path d="M9 4V3a1 1 0 0 1 1-1h5a1 1 0 0 1 1 1v1M4 8v11a2 2 0 0 0 2 2h1"/>',
                size: 15,
                color: C.accent2,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: '检测到邀请口令 ',
                        style: ts(12, color: C.text2),
                      ),
                      TextSpan(
                        text: '8 3 6 2 5 4',
                        style: numTs(12, w: FontWeight.w700, color: C.accent2),
                      ),
                    ],
                  ),
                ),
              ),
              Pressable(
                onTap: _fill,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: C.accent2.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '一键填入',
                    style: ts(12, w: FontWeight.w700, color: C.accent2),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_showPreview && _preview != null)
          RiseIn(
            index: 0,
            child: CardBox(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _preview!.name.characters.first,
                          style: ts(
                            20,
                            w: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _preview!.name,
                              style: ts(15, w: FontWeight.w700),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '房主:${_preview!.owner} · ${_preview!.members} 人在线',
                              style: numTs(11.5, color: C.text2),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '口令 ${_preview!.code}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(11.5, color: C.text2),
                            ),
                          ],
                        ),
                      ),
                      AppBadge(
                        _preview!.type == 'duo' ? '双人亲密房' : '多人房',
                        kind: 'ok',
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: AppButton(
                      '加入房间',
                      onTap: () {
                        if (!appState.joinRoom(_code)) {
                          _check();
                          return;
                        }
                        toast('已加入房间,正在同步播放');
                        go('lt-room');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Divider(color: C.surfaceBorder, height: 1),
        ),
        EntryRow(
          grad: const [Color(0xFF64748B), Color(0xFF334155)],
          icon: const AppSvg(
            '<path d="M3 7V5a2 2 0 0 1 2-2h2M17 3h2a2 2 0 0 1 2 2v2M21 17v2a2 2 0 0 1-2 2h-2M7 21H5a2 2 0 0 1-2-2v-2M3 12h18"/>',
            size: 19,
          ),
          title: '扫码加入',
          titleExtra: const AppBadge('暂不可用', kind: 'blocked'),
          sub: '扫描好友分享的邀请二维码',
          opacity: 0.55,
          onTap: () => toast('扫码加入依赖相机权限,当前暂不可用'),
        ),
      ],
    );
  }

  Widget _codeCell(int i) {
    return SizedBox(
      width: 46,
      height: 56,
      child: KeyboardListener(
        focusNode: FocusNode(skipTraversal: true),
        onKeyEvent: (e) {
          if (e is KeyDownEvent &&
              e.logicalKey == LogicalKeyboardKey.backspace &&
              _ctrls[i].text.isEmpty &&
              i > 0) {
            _focus[i - 1].requestFocus();
          }
        },
        child: TextField(
          controller: _ctrls[i],
          focusNode: _focus[i],
          maxLength: 1,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: numTs(23, w: FontWeight.w800),
          cursorColor: C.accent,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) => _onInput(i, v),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: C.surface,
            contentPadding: EdgeInsets.zero,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: C.surfaceBorder, width: 1.5),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: C.accent, width: 1.5),
            ),
          ),
        ),
      ),
    );
  }
}
