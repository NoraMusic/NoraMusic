import '../discover/discover_sheets.dart';
import '../player/player_sheets.dart';
import '../settings/settings_sheets.dart';
import '../together/lt_sheets.dart';
import 'sheet_registry.dart';
import 'song_ops.dart';

// 在 main() 中调用一次,注册全部全局弹层。
void registerAllSheets() {
  sheetBuilders.addAll({
    // 播放器
    'queue': sheetQueue,
    'comments': sheetComments,
    'player-more': sheetPlayerMore,
    'song-actions': sheetSongActions,
    'share-menu': sheetShareMenu,
    // 发现 / 音乐库
    'src-pick': sheetSrcPick,
    'chart-list': sheetChartList,
    'pl-create': sheetPlCreate,
    'pl-pick': sheetPlPick,
    'local-song-actions': sheetLocalSongActions,
    // 列表歌曲操作(加入队列/下载)
    'song-ops': sheetSongOps,
    // 设置 / 音源
    'src-import': sheetSrcImport,
    'src-log': sheetSrcLog,
    // 一起听
    'lt-request': sheetLtRequest,
    'lt-invite': sheetLtInvite,
    'lt-members': sheetLtMembers,
    'lt-member-actions': sheetLtMemberActions,
  });
}
