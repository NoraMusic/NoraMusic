import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'account/account.dart';
import 'account/account_profile.dart';
import 'account/cloud_server.dart';
import 'account/cloud_sync.dart';
import 'discover/album.dart';
import 'discover/artist.dart';
import 'discover/pl_detail.dart';
import 'discover/search.dart';
import 'library/downloads.dart';
import 'library/favorites.dart';
import 'library/local_music.dart';
import 'library/pl_import.dart';
import 'library/pl_refresh.dart';
import 'library/pl_user.dart';
import 'library/recent.dart';
import 'main/index.dart';
import 'player/audio_effects.dart';
import 'player/audio_output_compare.dart';
import 'player/drive_mode.dart';
import 'player/player_screen.dart';
import 'player/song_info.dart';
import 'settings/assistant.dart';
import 'settings/assistant_settings.dart';
import 'settings/assistant_tools.dart';
import 'settings/bt_lyrics.dart';
import 'settings/cast.dart';
import 'settings/dir_monitor.dart';
import 'settings/floating_lyrics.dart';
import 'settings/lx_sync.dart';
import 'settings/maintenance.dart';
import 'settings/nav_settings.dart';
import 'settings/recognition.dart';
import 'settings/settings.dart';
import 'settings/settings_search.dart';
import 'settings/share_create.dart';
import 'settings/share_poster.dart';
import 'settings/sources.dart';
import 'settings/storage.dart';
import 'settings/system_access.dart';
import 'settings/update.dart';
import 'together/lt_create.dart';
import 'together/lt_join.dart';
import 'together/lt_recent.dart';
import 'together/lt_room.dart';
import 'together/lt_settings.dart';

// 屏幕注册表:所有页面 builders 统一合并。
final Map<String, Widget Function()> _builders = {
  ...mainScreenBuilders,
  // 播放组
  'player': () => const PlayerScreen(),
  'drive-mode': () => const DriveModeScreen(),
  'song-info': () => const SongInfoScreen(),
  'audio-effects': () => const AudioEffectsScreen(),
  'audio-output-compare': () => const AudioOutputCompareScreen(),
  // 发现
  'search': () => const SearchScreen(),
  'pl-detail': () => const PlDetailScreen(),
  'artist': () => const ArtistScreen(),
  'album': () => const AlbumScreen(),
  // 音乐库
  'favorites': () => const FavoritesScreen(),
  'pl-user': () => const PlUserScreen(),
  'pl-refresh': () => const PlRefreshScreen(),
  'pl-import': () => const PlImportScreen(),
  'local-music': () => const LocalMusicScreen(),
  'recent': () => const RecentScreen(),
  'downloads': () => const DownloadsScreen(),
  // 一起听
  'lt-create': () => const LtCreateScreen(),
  'lt-join': () => const LtJoinScreen(),
  'lt-room': () => const LtRoomScreen(),
  'lt-settings': () => const LtSettingsScreen(),
  'lt-recent': () => const LtRecentScreen(),
  // 账号
  'account': () => const AccountScreen(),
  'account-profile': () => const AccountProfileScreen(),
  'cloud-server': () => const CloudServerScreen(),
  'cloud-sync': () => const CloudSyncScreen(),
  // 设置
  'settings': () => const SettingsScreen(),
  'settings-search': () => const SettingsSearchScreen(),
  'nav-settings': () => const NavSettingsScreen(),
  'sources': () => const SourcesScreen(),
  'lx-sync': () => const LxSyncScreen(),
  'dir-monitor': () => const DirMonitorScreen(),
  'storage': () => const StorageScreen(),
  'maintenance': () => const MaintenanceScreen(),
  'system-access': () => const SystemAccessScreen(),
  'update': () => const UpdateScreen(),
  'floating-lyrics': () => const FloatingLyricsScreen(),
  'bt-lyrics': () => const BtLyricsScreen(),
  'cast': () => const CastScreen(),
  'recognition': () => const RecognitionScreen(),
  'share-create': () => const ShareCreateScreen(),
  'share-poster': () => const SharePosterScreen(),
  'assistant': () => const AssistantScreen(),
  'assistant-settings': () => const AssistantSettingsScreen(),
  'assistant-tools': () => const AssistantToolsScreen(),
};

Widget buildScreen(String id) {
  final b = _builders[id];
  if (b != null) return b();
  return _PlaceholderScreen(id);
}

class _PlaceholderScreen extends StatelessWidget {
  final String id;
  const _PlaceholderScreen(this.id);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text('未实现:$id', style: ts(16, color: C.text2)),
    );
  }
}
