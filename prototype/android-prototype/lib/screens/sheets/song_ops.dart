import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/icons.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import '../discover/discover_sheets.dart';

// 列表歌曲操作弹层:目标歌曲由 appState.actionSong 指定。
// 目前支持:加入队列、下载(选择音质)。

// (音质名, 说明, 体积)
const _dlQualities = [
  ('标准', '128kbps · 省流量', '4.8MB'),
  ('高品质', '320kbps · 兼顾音质与流量', '9.6MB'),
  ('无损', 'FLAC · 建议 Wi-Fi 环境', '32.4MB'),
];

void sheetSongOps(BuildContext context) {
  final s = appState.actionSong;
  if (s == null) return;
  showAppSheet(
    context,
    title: '${s.title} - ${s.artist}',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetItem(
          icon: AppSvg(AppIconPaths.more, size: 18, color: C.text),
          label: '加入歌单',
          onTap: () {
            Navigator.of(context).pop();
            sheetPlPick(context);
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="${AppIconPaths.play}"/>',
            size: 18,
            color: C.text,
          ),
          label: '下一首播放',
          onTap: () {
            final added = appState.playNext(s);
            Navigator.of(context).pop();
            toast(added ? '已加入下一首播放' : '当前正在播放这首歌');
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M4 6h16M4 12h16M4 18h10"/><path d="M18 15v6M15 18h6"/>',
            size: 18,
            color: C.text,
          ),
          label: '加入队列',
          onTap: () {
            if (!appState.enqueueSong(s)) {
              toast('该歌曲已在播放队列中');
            } else {
              toast('已加入播放队列');
            }
            Navigator.of(context).pop();
          },
        ),
        SheetItem(
          icon: AppSvg(AppIconPaths.download, size: 18, color: C.text),
          label: '下载',
          onTap: () {
            Navigator.of(context).pop();
            if (appState.isDownloaded(s.id)) {
              toast('已下载过「${s.title}」');
              return;
            }
            sheetDlQuality(context);
          },
        ),
      ],
    ),
  );
}

void sheetDlQuality(BuildContext context) {
  final s = appState.actionSong;
  if (s == null) return;
  showAppSheet(
    context,
    title: '选择下载音质',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final q in _dlQualities)
          SheetItem(
            icon: AppSvg(AppIconPaths.download, size: 18, color: C.text),
            label: q.$1,
            trailing: Text('${q.$2} · ${q.$3}', style: ts(11, color: C.text2)),
            onTap: () {
              appState.dlTasks.removeWhere((t) => t.songId == s.id);
              appState.dlTasks.insert(
                0,
                DownloadTask(s.id, q.$1, q.$3, 0, DlStatus.downloading),
              );
              appState.refresh();
              Navigator.of(context).pop();
              toast('已开始下载:「${s.title}」${q.$1}音质');
            },
          ),
      ],
    ),
  );
}
