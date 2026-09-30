import 'package:flutter/material.dart';

/// 组件元数据
///
/// 描述一个可替换组件的详细信息
class ComponentMetadata {
  const ComponentMetadata({
    required this.id,
    required this.displayName,
    required this.description,
    this.isReplaceable = true,
    this.requiredProps = const {},
    this.optionalProps = const {},
    this.defaultBuilder,
    this.category = 'Common',
  });

  /// 组件 ID（唯一标识符）
  final String id;

  /// 显示名称（用于 UI）
  final String displayName;

  /// 组件描述
  final String description;

  /// 是否可以被替换
  final bool isReplaceable;

  /// 必需的 Props（属性名 -> 类型）
  final Map<String, Type> requiredProps;

  /// 可选的 Props（属性名 -> 默认值）
  final Map<String, dynamic> optionalProps;

  /// 默认构建器（原生实现）
  final WidgetBuilder? defaultBuilder;

  /// 组件分类
  final String category;

  /// 复制并修改
  ComponentMetadata copyWith({
    String? id,
    String? displayName,
    String? description,
    bool? isReplaceable,
    Map<String, Type>? requiredProps,
    Map<String, dynamic>? optionalProps,
    WidgetBuilder? defaultBuilder,
    String? category,
  }) {
    return ComponentMetadata(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      description: description ?? this.description,
      isReplaceable: isReplaceable ?? this.isReplaceable,
      requiredProps: requiredProps ?? this.requiredProps,
      optionalProps: optionalProps ?? this.optionalProps,
      defaultBuilder: defaultBuilder ?? this.defaultBuilder,
      category: category ?? this.category,
    );
  }

  @override
  String toString() {
    return 'ComponentMetadata(id: $id, displayName: $displayName, category: $category)';
  }
}

/// 组件注册表
///
/// 管理所有可替换组件的元数据和自定义实现
class ComponentRegistry {
  ComponentRegistry._();

  static final ComponentRegistry instance = ComponentRegistry._();

  final Map<String, ComponentMetadata> _metadata = {};
  final Map<String, WidgetBuilder> _customBuilders = {};

  /// 注册组件元数据
  void registerMetadata(ComponentMetadata metadata) {
    _metadata[metadata.id] = metadata;
  }

  /// 批量注册组件元数据
  void registerAll(List<ComponentMetadata> metadataList) {
    for (final metadata in metadataList) {
      registerMetadata(metadata);
    }
  }

  /// 获取组件元数据
  ComponentMetadata? getMetadata(String id) {
    return _metadata[id];
  }

  /// 注册自定义构建器
  void registerCustomBuilder(String id, WidgetBuilder builder) {
    if (!_metadata.containsKey(id)) {
      throw Exception('Component $id not found in metadata registry');
    }

    final metadata = _metadata[id]!;
    if (!metadata.isReplaceable) {
      throw Exception('Component $id is not replaceable');
    }

    _customBuilders[id] = builder;
  }

  /// 替换已有的自定义构建器
  void replaceCustomBuilder(String id, WidgetBuilder builder) {
    registerCustomBuilder(id, builder); // 同样的逻辑
  }

  /// 移除自定义构建器（恢复默认）
  void removeCustomBuilder(String id) {
    _customBuilders.remove(id);
  }

  /// 获取构建器（自定义优先，否则使用默认）
  WidgetBuilder? getBuilder(String id) {
    return _customBuilders[id] ?? _metadata[id]?.defaultBuilder;
  }

  /// 检查组件是否有自定义实现
  bool hasCustomBuilder(String id) {
    return _customBuilders.containsKey(id);
  }

  /// 获取所有已注册的组件 ID
  List<String> getAllComponentIds() {
    return _metadata.keys.toList();
  }

  /// 按分类获取组件
  Map<String, List<ComponentMetadata>> getComponentsByCategory() {
    final result = <String, List<ComponentMetadata>>{};

    for (final metadata in _metadata.values) {
      result.putIfAbsent(metadata.category, () => []).add(metadata);
    }

    return result;
  }

  /// 获取所有可替换的组件
  List<ComponentMetadata> getReplaceableComponents() {
    return _metadata.values.where((m) => m.isReplaceable).toList();
  }

  /// 清除所有自定义构建器
  void clearCustomBuilders() {
    _customBuilders.clear();
  }

  /// 清除所有注册数据
  void clear() {
    _metadata.clear();
    _customBuilders.clear();
  }

  /// 获取统计信息
  Map<String, dynamic> getStats() {
    return {
      'totalComponents': _metadata.length,
      'replaceableComponents': getReplaceableComponents().length,
      'customizedComponents': _customBuilders.length,
      'categories': getComponentsByCategory().keys.toList(),
    };
  }
}

/// 默认组件元数据定义
class DefaultComponentMetadata {
  DefaultComponentMetadata._();

  /// 获取所有默认元数据
  static List<ComponentMetadata> getAll() {
    return [
      // 播放器相关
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

  // ========== 播放器相关 ==========

  static const playerPage = ComponentMetadata(
    id: 'player_page',
    displayName: 'Player Page',
    description: 'Full-screen player page with cover art, lyrics, and controls',
    category: 'Player',
    requiredProps: {
      'track': Object, // Track 对象
      'isPlaying': bool,
      'position': Duration,
      'duration': Duration,
    },
    optionalProps: {
      'showLyrics': true,
      'showQueue': true,
    },
  );

  static const nowPlayingBar = ComponentMetadata(
    id: 'now_playing_bar',
    displayName: 'Now Playing Bar',
    description: 'Mini player at the bottom of the screen',
    category: 'Player',
    requiredProps: {
      'track': Object,
      'isPlaying': bool,
    },
  );

  static const playerControls = ComponentMetadata(
    id: 'player_controls',
    displayName: 'Player Controls',
    description: 'Playback control buttons (play/pause, previous, next)',
    category: 'Player',
    requiredProps: {
      'isPlaying': bool,
    },
  );

  static const playButton = ComponentMetadata(
    id: 'play_button',
    displayName: 'Play Button',
    description: 'Single play/pause button',
    category: 'Player',
    requiredProps: {
      'isPlaying': bool,
    },
    optionalProps: {
      'size': 48.0,
    },
  );

  static const progressBar = ComponentMetadata(
    id: 'progress_bar',
    displayName: 'Progress Bar',
    description: 'Track progress slider',
    category: 'Player',
    requiredProps: {
      'position': Duration,
      'duration': Duration,
    },
  );

  static const lyricsView = ComponentMetadata(
    id: 'lyrics_view',
    displayName: 'Lyrics View',
    description: 'Scrollable lyrics display',
    category: 'Player',
    requiredProps: {
      'lyrics': String,
      'currentTime': Duration,
    },
  );

  static const coverArt = ComponentMetadata(
    id: 'cover_art',
    displayName: 'Cover Art',
    description: 'Album or track cover image',
    category: 'Player',
    requiredProps: {
      'imageUrl': String,
    },
    optionalProps: {
      'size': 300.0,
      'borderRadius': 16.0,
    },
  );

  // ========== 列表项 ==========

  static const trackListItem = ComponentMetadata(
    id: 'track_list_item',
    displayName: 'Track List Item',
    description: 'Single track in a list',
    category: 'List Items',
    requiredProps: {
      'track': Object,
    },
    optionalProps: {
      'showCover': true,
      'showDuration': true,
      'showMenu': true,
    },
  );

  static const playlistCard = ComponentMetadata(
    id: 'playlist_card',
    displayName: 'Playlist Card',
    description: 'Playlist card in grid or list',
    category: 'List Items',
    requiredProps: {
      'playlist': Object,
    },
  );

  static const albumCard = ComponentMetadata(
    id: 'album_card',
    displayName: 'Album Card',
    description: 'Album card in grid or list',
    category: 'List Items',
    requiredProps: {
      'album': Object,
    },
  );

  static const artistCard = ComponentMetadata(
    id: 'artist_card',
    displayName: 'Artist Card',
    description: 'Artist card in grid or list',
    category: 'List Items',
    requiredProps: {
      'artist': Object,
    },
  );

  // ========== 页面 ==========

  static const libraryPage = ComponentMetadata(
    id: 'library_page',
    displayName: 'Library Page',
    description: 'Music library main page',
    category: 'Pages',
  );

  static const searchPage = ComponentMetadata(
    id: 'search_page',
    displayName: 'Search Page',
    description: 'Search interface',
    category: 'Pages',
  );

  static const profilePage = ComponentMetadata(
    id: 'profile_page',
    displayName: 'Profile Page',
    description: 'User profile page',
    category: 'Pages',
  );

  static const settingsPage = ComponentMetadata(
    id: 'settings_page',
    displayName: 'Settings Page',
    description: 'Application settings',
    category: 'Pages',
  );

  // ========== 导航 ==========

  static const appBar = ComponentMetadata(
    id: 'app_bar',
    displayName: 'App Bar',
    description: 'Top application bar',
    category: 'Navigation',
    optionalProps: {
      'title': '',
      'showBackButton': false,
    },
  );

  static const bottomNavBar = ComponentMetadata(
    id: 'bottom_nav_bar',
    displayName: 'Bottom Navigation Bar',
    description: 'Bottom navigation bar',
    category: 'Navigation',
    requiredProps: {
      'currentRoute': String,
    },
  );

  static const drawer = ComponentMetadata(
    id: 'drawer',
    displayName: 'Drawer',
    description: 'Side navigation drawer',
    category: 'Navigation',
  );

  // ========== 通用 ==========

  static const loadingIndicator = ComponentMetadata(
    id: 'loading_indicator',
    displayName: 'Loading Indicator',
    description: 'Loading spinner or progress indicator',
    category: 'Common',
  );

  static const errorView = ComponentMetadata(
    id: 'error_view',
    displayName: 'Error View',
    description: 'Error message display',
    category: 'Common',
    requiredProps: {
      'message': String,
    },
  );

  static const emptyStateView = ComponentMetadata(
    id: 'empty_state_view',
    displayName: 'Empty State View',
    description: 'Empty state placeholder',
    category: 'Common',
    optionalProps: {
      'message': 'No items found',
      'icon': 'music_note',
    },
  );
}
