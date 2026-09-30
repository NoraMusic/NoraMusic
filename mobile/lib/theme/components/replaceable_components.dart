/// 可替换组件 ID 常量
///
/// 定义应用中可以被主题替换的组件
class ReplaceableComponents {
  ReplaceableComponents._();

  // ========== 播放器相关 ==========

  /// 播放器页面（完整页面）
  static const String playerPage = 'player_page';

  /// 正在播放栏（底部迷你播放器）
  static const String nowPlayingBar = 'now_playing_bar';

  /// 播放控制组（播放/暂停/上一首/下一首）
  static const String playerControls = 'player_controls';

  /// 播放按钮（单个按钮）
  static const String playButton = 'play_button';

  /// 进度条
  static const String progressBar = 'progress_bar';

  /// 歌词显示
  static const String lyricsView = 'lyrics_view';

  /// 封面展示
  static const String coverArt = 'cover_art';

  // ========== 列表项相关 ==========

  /// 曲目列表项
  static const String trackListItem = 'track_list_item';

  /// 播放列表卡片
  static const String playlistCard = 'playlist_card';

  /// 专辑卡片
  static const String albumCard = 'album_card';

  /// 艺术家卡片
  static const String artistCard = 'artist_card';

  // ========== 页面 ==========

  /// 音乐库页面
  static const String libraryPage = 'library_page';

  /// 搜索页面
  static const String searchPage = 'search_page';

  /// 个人资料页面
  static const String profilePage = 'profile_page';

  /// 设置页面
  static const String settingsPage = 'settings_page';

  // ========== 导航组件 ==========

  /// 应用顶部栏
  static const String appBar = 'app_bar';

  /// 底部导航栏
  static const String bottomNavBar = 'bottom_nav_bar';

  /// 侧边抽屉
  static const String drawer = 'drawer';

  // ========== 通用组件 ==========

  /// 加载指示器
  static const String loadingIndicator = 'loading_indicator';

  /// 错误视图
  static const String errorView = 'error_view';

  /// 空状态视图
  static const String emptyStateView = 'empty_state_view';

  // ========== 辅助方法 ==========

  /// 获取所有可替换组件 ID
  static List<String> getAllComponentIds() {
    return [
      // 播放器
      playerPage,
      nowPlayingBar,
      playerControls,
      playButton,
      progressBar,
      lyricsView,
      coverArt,
      // 列表项
      trackListItem,
      playlistCard,
      albumCard,
      artistCard,
      // 页面
      libraryPage,
      searchPage,
      profilePage,
      settingsPage,
      // 导航
      appBar,
      bottomNavBar,
      drawer,
      // 通用
      loadingIndicator,
      errorView,
      emptyStateView,
    ];
  }

  /// 判断组件 ID 是否有效
  static bool isValidComponentId(String id) {
    return getAllComponentIds().contains(id);
  }

  /// 获取组件分类
  static String getComponentCategory(String id) {
    if ([playerPage, nowPlayingBar, playerControls, playButton, progressBar, lyricsView, coverArt].contains(id)) {
      return 'Player';
    } else if ([trackListItem, playlistCard, albumCard, artistCard].contains(id)) {
      return 'List Items';
    } else if ([libraryPage, searchPage, profilePage, settingsPage].contains(id)) {
      return 'Pages';
    } else if ([appBar, bottomNavBar, drawer].contains(id)) {
      return 'Navigation';
    } else if ([loadingIndicator, errorView, emptyStateView].contains(id)) {
      return 'Common';
    }
    return 'Unknown';
  }
}
