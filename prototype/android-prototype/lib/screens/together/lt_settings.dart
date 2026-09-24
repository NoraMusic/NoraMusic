import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/router.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';
import 'd_widgets.dart';
import 'lt_room.dart';

class LtSettingsScreen extends StatefulWidget {
  const LtSettingsScreen({super.key});

  @override
  State<LtSettingsScreen> createState() => _LtSettingsScreenState();
}

class _LtSettingsScreenState extends State<LtSettingsScreen> {
  late final _nameCtl = TextEditingController(
    text: appState.currentRoom?.name ?? '',
  );
  String get _roomCode => appState.currentRoom?.code ?? '';
  bool get _isOwner => appState.currentRoom?.isOwner == true;

  late bool _appr = appState.currentRoom?.needApproval ?? false;
  late bool _invite = appState.currentRoom?.allowInvite ?? false;
  bool _nAppr = true; // 点歌审批通知
  bool _nMember = true; // 成员变动通知
  bool _nChat = false; // 聊天消息通知
  bool _paused = false; // 暂停收听

  @override
  void dispose() {
    _nameCtl.dispose();
    super.dispose();
  }

  void _toggle(bool cur, ValueChanged<bool> set, String label) {
    final v = !cur;
    setState(() => set(v));
    toast(label + (v ? ' 已开启' : ' 已关闭'));
  }

  void _copyCode() {
    Clipboard.setData(ClipboardData(text: _roomCode));
    toast('口令已复制:$_roomCode');
  }

  void _save() {
    final name = _nameCtl.text.trim();
    if (!_isOwner) {
      toast('仅房主可修改房间设置');
      return;
    }
    if (name.isEmpty) {
      toast('请输入房间名称');
      return;
    }
    appState.updateRoom(name: name, needApproval: _appr, allowInvite: _invite);
    toast('房间设置已保存:$name');
  }

  void _dissolve() {
    if (!_isOwner) {
      toast('仅房主可解散房间');
      return;
    }
    showAppDialog(
      context,
      title: '解散房间',
      message: '解散后所有成员将被移出,队列与聊天记录将清空,该操作不可恢复。再次确认?',
      danger: true,
    ).then((ok) {
      if (ok == true && mounted) {
        clearRoomDemo(_roomCode);
        appState.leaveRoom(dissolve: true);
        toast('房间已解散');
        go('together');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('房间设置'),
        const SectionTitle('房间信息'),
        const SizedBox(height: 12),
        RiseIn(index: 0, child: _infoCard()),
        const SizedBox(height: 24),
        const SectionTitle('权限'),
        const SizedBox(height: 12),
        RiseIn(index: 1, child: _permCard()),
        const SizedBox(height: 24),
        const SectionTitle('消息通知'),
        const SizedBox(height: 12),
        RiseIn(index: 2, child: _notifyCard()),
        const SizedBox(height: 24),
        const SectionTitle('个人'),
        const SizedBox(height: 12),
        RiseIn(index: 3, child: _personalCard()),
        const SizedBox(height: 24),
        const SectionTitle('危险操作'),
        const SizedBox(height: 12),
        RiseIn(index: 4, child: _dangerCard()),
      ],
    );
  }

  Widget _infoCard() {
    return CardBox(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('房间名称', style: ts(13, w: FontWeight.w700)),
          AccField(
            icon: AppSvg(
              '<path d="M17 3l4 4L8 20l-5 1 1-5L17 3z"/>',
              size: 16,
              color: C.text2,
            ),
            controller: _nameCtl,
            maxLength: 30,
            margin: const EdgeInsets.only(top: 10),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('房间口令', style: ts(13, w: FontWeight.w700)),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(_roomCode, style: numTs(12, color: C.text2)),
                  ),
                ],
              ),
              AppButton(
                '复制口令',
                ghost: true,
                fontSize: 12.5,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                onTap: _copyCode,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: AppButton('保存修改', onTap: _save),
          ),
        ],
      ),
    );
  }

  Widget _permCard() {
    return CardBox(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          DspRow(
            title: '点歌需审批',
            desc: '成员点歌后需房主或管理员通过',
            trailing: AppSwitch(
              value: _appr,
              onChanged: (_) {
                if (!_isOwner) {
                  toast('仅房主可修改房间设置');
                  return;
                }
                if (appState.currentRoom?.type == 'duo') {
                  toast('双人房点歌无需审批');
                  return;
                }
                _toggle(_appr, (v) => _appr = v, '点歌审批');
              },
            ),
          ),
          DspRow(
            title: '允许成员邀请',
            desc: '成员可将口令分享给其他好友',
            trailing: AppSwitch(
              value: _invite,
              onChanged: (_) {
                if (!_isOwner) {
                  toast('仅房主可修改房间设置');
                  return;
                }
                _toggle(_invite, (v) => _invite = v, '成员邀请');
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _notifyCard() {
    return CardBox(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          DspRow(
            title: '点歌审批',
            desc: '有新的点歌申请时提醒我',
            trailing: AppSwitch(
              value: _nAppr,
              onChanged: (_) => _toggle(_nAppr, (v) => _nAppr = v, '点歌审批通知'),
            ),
          ),
          DspRow(
            title: '成员变动',
            desc: '成员加入 / 离开时提醒我',
            trailing: AppSwitch(
              value: _nMember,
              onChanged: (_) =>
                  _toggle(_nMember, (v) => _nMember = v, '成员变动通知'),
            ),
          ),
          DspRow(
            title: '聊天消息',
            desc: '房间聊天新消息提醒',
            trailing: AppSwitch(
              value: _nChat,
              onChanged: (_) => _toggle(_nChat, (v) => _nChat = v, '聊天消息通知'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _personalCard() {
    return CardBox(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          DspRow(
            title: '暂停收听',
            desc: '仅自己暂停,不影响房间内其他成员',
            trailing: AppSwitch(
              value: _paused,
              onChanged: (_) => _toggle(_paused, (v) => _paused = v, '暂停收听'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dangerCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.danger.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          DspRow(
            title: '转让房主',
            desc: '将房主权限移交给其他成员',
            titleExtra: const AppBadge('即将支持'),
            trailing: AppSvg(
              '<path d="M9 6l6 6-6 6"/>',
              size: 17,
              color: C.text2,
            ),
            onTap: () => toast('转让房主功能暂未开放,可在成员管理中操作(演示)'),
          ),
          DspRow(
            title: '解散房间',
            titleColor: C.danger,
            desc: '解散后所有成员被移出,队列与聊天记录清空',
            trailing: AppSvg(
              '<path d="M4 7h16M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M6 7l1 13a1 1 0 0 0 1 1h8a1 1 0 0 0 1-1l1-13"/>',
              size: 17,
              color: C.danger,
            ),
            onTap: _dissolve,
          ),
        ],
      ),
    );
  }
}
