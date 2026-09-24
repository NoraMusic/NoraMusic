import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';
import 'd_widgets.dart';

class LtRecentScreen extends StatefulWidget {
  const LtRecentScreen({super.key});

  @override
  State<LtRecentScreen> createState() => _LtRecentScreenState();
}

class _LtRecentScreenState extends State<LtRecentScreen> {
  List<RoomSession> get _rooms => appState.recentRooms;

  Future<void> _clear() async {
    final ok = await showAppDialog(
      context,
      title: '清空最近房间',
      message: '将清空全部最近房间记录。',
    );
    if (ok == true && mounted) {
      setState(appState.clearRecentRooms);
      toast('已清空最近房间');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop(
          '最近房间',
          trailing: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _clear,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '清空',
                style: ts(13, w: FontWeight.w600, color: C.danger),
              ),
            ),
          ),
        ),
        NoticeBar(
          icon: const AppSvg(
            '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
            size: 15,
          ),
          margin: const EdgeInsets.only(top: 2, bottom: 14),
          children: [
            Expanded(
              child: Text(
                '长按房间可删除该条记录。',
                style: ts(12, color: C.text2, height: 1.5),
              ),
            ),
          ],
        ),
        if (_rooms.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 44),
            child: Column(
              children: [
                Text('暂无最近房间', style: ts(13, color: C.text2)),
                const SizedBox(height: 6),
                Text('创建或加入房间后会显示在这里', style: ts(11, color: C.text2)),
              ],
            ),
          )
        else
          for (var i = 0; i < _rooms.length; i++)
            RiseIn(
              index: i,
              child: EntryRow(
                grad: const [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
                icon: const AppSvg(
                  '<path d="M4 12a8 8 0 0 1 16 0M4 12v5a2 2 0 0 0 2 2h1v-7H6a2 2 0 0 0-2 0zM20 12v5a2 2 0 0 1-2 2h-1v-7h1a2 2 0 0 1 2 0z"/>',
                  size: 19,
                ),
                title: _rooms[i].name,
                sub: '口令 ${_rooms[i].code} · ${_rooms[i].members} 人',
                numSub: true,
                trailing: Pressable(
                  onTap: () {
                    final r = _rooms[i];
                    setState(() => appState.removeRecentRoom(r.code));
                    toast('已删除「${r.name}」记录');
                  },
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: C.surface2,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: AppSvg(
                      '<path d="M6 6l12 12M18 6L6 18"/>',
                      size: 13,
                      color: C.text2,
                    ),
                  ),
                ),
                onTap: () {
                  final r = _rooms[i];
                  appState.enterRoom(r);
                  toast('正在进入「${r.name}」…');
                  go('lt-room');
                },
                onLongPress: () {
                  final r = _rooms[i];
                  setState(() => appState.removeRecentRoom(r.code));
                  toast('已删除「${r.name}」记录');
                },
              ),
            ),
      ],
    );
  }
}
