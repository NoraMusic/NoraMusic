import 'package:flutter/material.dart';
import 'package:noramusic/theme/scripting/theme_context.dart';
import 'component_context.dart';
import 'widget_builder.dart';

/// 原生组件桥接
///
/// 允许自定义组件使用应用的原生组件
class NativeComponentBridge {
  NativeComponentBridge(this.themeContext);

  final ThemeContext themeContext;

  /// 从描述创建原生组件
  Widget? buildNativeComponent(
    String componentId,
    Map<String, dynamic> props,
    ComponentContext context,
  ) {
    // 根据组件 ID 返回对应的原生组件
    // 这里只是示例，实际需要根据具体组件实现

    switch (componentId) {
      case 'NowPlayingBar':
        return _buildNowPlayingBar(props, context);

      case 'PlayButton':
        return _buildPlayButton(props, context);

      case 'ProgressBar':
        return _buildProgressBar(props, context);

      case 'TrackListItem':
        return _buildTrackListItem(props, context);

      default:
        debugPrint('⚠️ Unknown native component: $componentId');
        return null;
    }
  }

  /// 构建正在播放栏
  Widget _buildNowPlayingBar(
    Map<String, dynamic> props,
    ComponentContext context,
  ) {
    // 简化示例：实际应该使用真实的 NowPlayingBar 组件
    return Container(
      height: 64,
      color: context.colorScheme.surface,
      child: Row(
        children: [
          // 封面缩略图
          Container(
            width: 48,
            height: 48,
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: context.colorScheme.primary.withOpacity(0.2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(Icons.music_note),
          ),

          // 曲目信息
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  props['trackName']?.toString() ?? 'Unknown Track',
                  style: context.textTheme.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  props['artistName']?.toString() ?? 'Unknown Artist',
                  style: context.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          // 播放按钮
          IconButton(
            icon: Icon(
              props['isPlaying'] == true ? Icons.pause : Icons.play_arrow,
            ),
            onPressed: () {
              // 触发播放/暂停
              debugPrint('Play/Pause tapped');
            },
          ),
        ],
      ),
    );
  }

  /// 构建播放按钮
  Widget _buildPlayButton(
    Map<String, dynamic> props,
    ComponentContext context,
  ) {
    final isPlaying = props['isPlaying'] == true;
    final size = (props['size'] as num?)?.toDouble() ?? 48.0;

    return IconButton(
      iconSize: size,
      icon: Icon(isPlaying ? Icons.pause_circle : Icons.play_circle),
      color: context.colorScheme.primary,
      onPressed: () {
        debugPrint('Play button pressed');
      },
    );
  }

  /// 构建进度条
  Widget _buildProgressBar(
    Map<String, dynamic> props,
    ComponentContext context,
  ) {
    final position = props['position'] as Duration? ?? Duration.zero;
    final duration = props['duration'] as Duration? ?? const Duration(minutes: 3);
    final progress = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Slider(
          value: progress.clamp(0.0, 1.0),
          onChanged: (value) {
            debugPrint('Seek to: ${value * 100}%');
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_formatDuration(position)),
              Text(_formatDuration(duration)),
            ],
          ),
        ),
      ],
    );
  }

  /// 构建曲目列表项
  Widget _buildTrackListItem(
    Map<String, dynamic> props,
    ComponentContext context,
  ) {
    return ListTile(
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: context.colorScheme.primary.withOpacity(0.2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Icon(Icons.music_note),
      ),
      title: Text(props['trackName']?.toString() ?? 'Unknown Track'),
      subtitle: Text(props['artistName']?.toString() ?? 'Unknown Artist'),
      trailing: Text(props['duration']?.toString() ?? '0:00'),
      onTap: () {
        debugPrint('Track tapped: ${props['trackName']}');
      },
    );
  }

  /// 格式化时长
  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// 检查原生组件是否存在
  bool hasNativeComponent(String componentId) {
    return [
      'NowPlayingBar',
      'PlayButton',
      'ProgressBar',
      'TrackListItem',
    ].contains(componentId);
  }
}

/// 服务桥接
///
/// 暴露应用服务给自定义组件
class ServiceBridge {
  ServiceBridge(this.themeContext);

  final ThemeContext themeContext;

  // ========== 播放控制服务 ==========

  /// 播放
  void play() {
    debugPrint('🎵 Service: play()');
    // themeContext.playback.play();
  }

  /// 暂停
  void pause() {
    debugPrint('⏸️ Service: pause()');
    // themeContext.playback.pause();
  }

  /// 切换播放/暂停
  void togglePlay() {
    if (themeContext.playback.isPlaying) {
      pause();
    } else {
      play();
    }
  }

  /// 上一首
  void previous() {
    debugPrint('⏮️ Service: previous()');
    // themeContext.playback.previous();
  }

  /// 下一首
  void next() {
    debugPrint('⏭️ Service: next()');
    // themeContext.playback.next();
  }

  /// 跳转到指定位置
  void seekTo(Duration position) {
    debugPrint('⏩ Service: seekTo($position)');
    // themeContext.playback.seekTo(position);
  }

  /// 播放指定曲目
  void playTrack(String trackId) {
    debugPrint('🎵 Service: playTrack($trackId)');
    // themeContext.playback.playTrack(trackId);
  }

  // ========== 导航服务 ==========

  /// 导航到路由
  void navigate(BuildContext context, String route) {
    debugPrint('🧭 Service: navigate($route)');
    // Navigator.of(context).pushNamed(route);
  }

  /// 返回上一页
  void goBack(BuildContext context) {
    debugPrint('◀️ Service: goBack()');
    Navigator.of(context).pop();
  }

  /// 导航到播放器页面
  void navigateToPlayer(BuildContext context) {
    navigate(context, '/player');
  }

  /// 导航到搜索页面
  void navigateToSearch(BuildContext context) {
    navigate(context, '/search');
  }

  /// 导航到音乐库页面
  void navigateToLibrary(BuildContext context) {
    navigate(context, '/library');
  }

  // ========== 数据服务 ==========

  /// 获取当前曲目
  Map<String, dynamic>? getCurrentTrack() {
    final track = themeContext.playback.currentTrack;
    if (track == null) return null;

    return {
      'id': track.id,
      'name': track.name,
      'artist': track.artist,
      'album': track.album,
      'coverUrl': track.coverUrl,
    };
  }

  /// 获取播放状态
  Map<String, dynamic> getPlaybackState() {
    return {
      'isPlaying': themeContext.playback.isPlaying,
      'currentTrack': getCurrentTrack(),
      'position': themeContext.playback.position?.inMilliseconds ?? 0,
      'duration': themeContext.playback.duration?.inMilliseconds ?? 0,
    };
  }

  /// 获取音频数据
  Map<String, dynamic> getAudioData() {
    return {
      'bass': themeContext.audio.bass,
      'mid': themeContext.audio.mid,
      'treble': themeContext.audio.treble,
      'volume': themeContext.audio.volume,
      'beatDetected': themeContext.audio.beatDetected,
    };
  }

  // ========== UI 服务 ==========

  /// 显示 SnackBar
  void showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// 显示对话框
  Future<void> showAlert(
    BuildContext context,
    String title,
    String message,
  ) {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// 显示确认对话框
  Future<bool> showConfirm(
    BuildContext context,
    String title,
    String message,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  // ========== 工具方法 ==========

  /// 格式化时长
  String formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// 格式化字节大小
  String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}

/// Props 验证器
///
/// 验证组件 Props 是否符合要求
class PropsValidator {
  /// 验证 Props
  void validate(
    Map<String, dynamic> props,
    Map<String, Type> requiredProps,
  ) {
    // 检查必需的 Props
    for (final entry in requiredProps.entries) {
      final key = entry.key;
      final type = entry.value;

      if (!props.containsKey(key)) {
        throw PropsValidationException(
          'Missing required prop: $key',
        );
      }

      final value = props[key];
      if (!_isTypeCompatible(value, type)) {
        throw PropsValidationException(
          'Invalid type for prop $key: expected $type, got ${value.runtimeType}',
        );
      }
    }
  }

  /// 验证单个 Prop
  void validateProp(
    String key,
    dynamic value,
    Type expectedType,
  ) {
    if (!_isTypeCompatible(value, expectedType)) {
      throw PropsValidationException(
        'Invalid type for prop $key: expected $expectedType, got ${value.runtimeType}',
      );
    }
  }

  /// 检查类型兼容性
  bool _isTypeCompatible(dynamic value, Type type) {
    if (value == null) return false;

    // 直接类型匹配
    if (value.runtimeType == type) return true;

    // 常见类型转换
    if (type == num && (value is int || value is double)) return true;
    if (type == int && value is int) return true;
    if (type == double && (value is double || value is int)) return true;
    if (type == String && value is String) return true;
    if (type == bool && value is bool) return true;
    if (type == List && value is List) return true;
    if (type == Map && value is Map) return true;

    // Object 类型接受任何非 null 值
    if (type == Object) return true;

    return false;
  }
}

/// Props 验证异常
class PropsValidationException implements Exception {
  PropsValidationException(this.message);

  final String message;

  @override
  String toString() => 'PropsValidationException: $message';
}
