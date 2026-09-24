import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import 'd_widgets.dart';

const ltRoomCode = '836254';

/// 成员操作弹层的当前目标成员(由 lt-members 点击时赋值)
Member? ltMemberTarget;

/* ---------- 点歌 ---------- */
void sheetLtRequest(BuildContext context) {
  showAppSheet(
    context,
    title: '点歌',
    maxHeightFrac: 0.8,
    child: StatefulBuilder(
      builder: (ctx, setSheet) {
        String query = '';
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Spacer(),
                const AppBadge('需审批', kind: 'plan'),
              ],
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: C.surfaceBorder),
              ),
              child: Row(
                children: [
                  AppSvg(
                    '<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>',
                    size: 14,
                    color: C.text2,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setSheet(() => query = v.trim()),
                      style: ts(13),
                      cursorColor: C.accent,
                      decoration: InputDecoration(
                        hintText: '搜索想点的歌',
                        hintStyle: ts(13, color: C.text2),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 11,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final w in ['晴天', '周杰伦', '王菲', '海阔天空', '孤勇者'])
                    Pressable(
                      onTap: () => setSheet(() => query = w),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: C.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(w, style: ts(12, color: C.text)),
                      ),
                    ),
                ],
              ),
            ),
            Builder(
              builder: (context) {
                final list = query.isEmpty
                    ? SONGS.take(6).toList()
                    : SONGS
                          .where(
                            (s) =>
                                s.title.contains(query) ||
                                s.artist.contains(query),
                          )
                          .toList();
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('未找到相关歌曲', style: ts(12, color: C.text2)),
                    ),
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final s in list)
                      SheetItem(
                        icon: CoverArt(song: s, size: 40, fontSize: 15),
                        label: s.title,
                        trailing: AppButton(
                          '点歌',
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 6,
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            toast('已提交点歌「${s.title}」,等待审批');
                          },
                        ),
                        onTap: () {},
                      ),
                  ],
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '批量点歌最多 50 首 · 提交后等待房主 / 管理员审批',
                textAlign: TextAlign.center,
                style: ts(11, color: C.text2),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/* ---------- 邀请 ---------- */
void sheetLtInvite(BuildContext context) {
  Widget invRow(String icon, String text, VoidCallback onCopy) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          AppSvg(icon, size: 15, color: C.text2),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(12.5, color: C.text2),
            ),
          ),
          const SizedBox(width: 10),
          AppButton(
            '复制',
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            onTap: onCopy,
          ),
        ],
      ),
    );
  }

  showAppSheet(
    context,
    title: '邀请好友一起听',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: () => toast('口令已复制:$ltRoomCode'),
          child: Container(
            padding: const EdgeInsets.all(18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  C.accent.withValues(alpha: 0.14),
                  C.accent2.withValues(alpha: 0.08),
                ],
              ),
              borderRadius: BorderRadius.circular(kRadiusM),
              border: Border.all(color: C.accent.withValues(alpha: 0.3)),
            ),
            child: Text(ltRoomCode, style: numTs(32, w: FontWeight.w800)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 7, bottom: 10),
          child: Text(
            '点击口令即可复制',
            textAlign: TextAlign.center,
            style: ts(11, color: C.text2),
          ),
        ),
        invRow(
          '<path d="M10 14a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.5 1.5M14 10a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.5-1.5"/>',
          'novamusic://lt/$ltRoomCode',
          () => toast('邀请链接已复制'),
        ),
        const SizedBox(height: 10),
        invRow(
          '<path d="M21 12a8 8 0 1 1-3.1-6.3L21 4l-1 3.6A7.9 7.9 0 0 1 21 12z"/>',
          '我正在 NoraMusic 听《夜曲》,口令 $ltRoomCode,快来一起听!',
          () => toast('分享文案已复制'),
        ),
        const SizedBox(height: 14),
        NoticeBar(
          margin: EdgeInsets.zero,
          icon: AppSvg(
            '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
            size: 15,
            color: C.accent,
          ),
          children: [
            Expanded(
              child: Text(
                '口令与链接 24 小时内有效;深链跳转依赖系统注册,正式版接入。',
                style: ts(12, color: C.text2, height: 1.5),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/* ---------- 成员管理 ---------- */
void sheetLtMembers(BuildContext context) {
  showAppSheet(
    context,
    title: '成员管理 · ${MEMBERS.length} 人',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in MEMBERS)
          SheetItem(
            icon: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: m.color, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(
                m.name.characters.first,
                style: ts(14, w: FontWeight.w700, color: Colors.white),
              ),
            ),
            label: m.name,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!m.online)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text('离线', style: ts(11, color: C.text2)),
                  ),
                AppBadge(
                  m.role,
                  kind: m.role == '房主'
                      ? 'ok'
                      : m.role == '管理员'
                      ? 'dev'
                      : 'plan',
                ),
              ],
            ),
            onTap: () {
              ltMemberTarget = m;
              Navigator.of(context).pop();
              sheetLtMemberActions(context);
            },
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '点击成员进行管理:任免管理员 / 转让房主 / 移出房间',
            textAlign: TextAlign.center,
            style: ts(11, color: C.text2),
          ),
        ),
      ],
    ),
  );
}

/* ---------- 成员操作 ---------- */
void sheetLtMemberActions(BuildContext context) {
  final m = ltMemberTarget;
  final isAdmin = m?.role == '管理员';
  showAppSheet(
    context,
    title: m?.name ?? '成员',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetItem(
          icon: AppSvg(
            '<path d="M12 3l7 3v5c0 4.5-3 8.5-7 10-4-1.5-7-5.5-7-10V6l7-3z"/>',
            size: 18,
            color: C.text,
          ),
          label: isAdmin ? '取消管理员' : '设为管理员',
          onTap: () {
            Navigator.of(context).pop();
            toast(
              isAdmin ? '已取消 ${m?.name} 的管理员(演示)' : '已设 ${m?.name} 为管理员(演示)',
            );
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M3 8l4 4 5-6 5 6 4-4v9H3z"/>',
            size: 18,
            color: C.text,
          ),
          label: '转让房主',
          onTap: () {
            Navigator.of(context).pop();
            toast('转让房主功能暂未开放(演示)');
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M17 8l5 5M22 8l-5 5"/>',
            size: 18,
            color: C.danger,
          ),
          label: '移出房间',
          color: C.danger,
          onTap: () {
            Navigator.of(context).pop();
            toast('已将 ${m?.name} 移出房间(演示)');
          },
        ),
      ],
    ),
  );
}
