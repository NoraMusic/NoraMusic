import 'package:flutter/material.dart';

/// Material Icons 映射表
///
/// 将字符串名称映射到 IconData
class MaterialIconMap {
  MaterialIconMap._();

  static const Map<String, IconData> _iconMap = {
    // ========== 播放控制 ==========
    'play_arrow': Icons.play_arrow,
    'pause': Icons.pause,
    'stop': Icons.stop,
    'skip_next': Icons.skip_next,
    'skip_previous': Icons.skip_previous,
    'fast_forward': Icons.fast_forward,
    'fast_rewind': Icons.fast_rewind,
    'replay': Icons.replay,
    'shuffle': Icons.shuffle,
    'repeat': Icons.repeat,
    'repeat_one': Icons.repeat_one,
    'play_circle': Icons.play_circle,
    'pause_circle': Icons.pause_circle,
    'play_circle_outline': Icons.play_circle_outline,
    'pause_circle_outline': Icons.pause_circle_outline,

    // ========== 音乐和音频 ==========
    'music_note': Icons.music_note,
    'library_music': Icons.library_music,
    'album': Icons.album,
    'mic': Icons.mic,
    'headset': Icons.headset,
    'volume_up': Icons.volume_up,
    'volume_down': Icons.volume_down,
    'volume_off': Icons.volume_off,
    'volume_mute': Icons.volume_mute,
    'equalizer': Icons.equalizer,
    'queue_music': Icons.queue_music,
    'playlist_play': Icons.playlist_play,
    'playlist_add': Icons.playlist_add,
    'playlist_add_check': Icons.playlist_add_check,

    // ========== 导航 ==========
    'home': Icons.home,
    'search': Icons.search,
    'person': Icons.person,
    'settings': Icons.settings,
    'menu': Icons.menu,
    'more_vert': Icons.more_vert,
    'more_horiz': Icons.more_horiz,
    'arrow_back': Icons.arrow_back,
    'arrow_forward': Icons.arrow_forward,
    'arrow_upward': Icons.arrow_upward,
    'arrow_downward': Icons.arrow_downward,
    'close': Icons.close,
    'check': Icons.check,
    'add': Icons.add,
    'remove': Icons.remove,

    // ========== 媒体 ==========
    'favorite': Icons.favorite,
    'favorite_border': Icons.favorite_border,
    'share': Icons.share,
    'download': Icons.download,
    'upload': Icons.upload,
    'cloud_download': Icons.cloud_download,
    'cloud_upload': Icons.cloud_upload,
    'folder': Icons.folder,
    'folder_open': Icons.folder_open,
    'image': Icons.image,
    'photo': Icons.photo,
    'camera': Icons.camera,
    'video_library': Icons.video_library,

    // ========== 编辑 ==========
    'edit': Icons.edit,
    'delete': Icons.delete,
    'save': Icons.save,
    'undo': Icons.undo,
    'redo': Icons.redo,
    'copy': Icons.copy,
    'cut': Icons.cut,
    'paste': Icons.paste,

    // ========== 通信 ==========
    'email': Icons.email,
    'message': Icons.message,
    'chat': Icons.chat,
    'notifications': Icons.notifications,
    'notifications_off': Icons.notifications_off,

    // ========== 状态 ==========
    'error': Icons.error,
    'error_outline': Icons.error_outline,
    'warning': Icons.warning,
    'info': Icons.info,
    'info_outline': Icons.info_outline,
    'help': Icons.help,
    'help_outline': Icons.help_outline,
    'check_circle': Icons.check_circle,
    'check_circle_outline': Icons.check_circle_outline,
    'cancel': Icons.cancel,

    // ========== 设备 ==========
    'phone': Icons.phone,
    'tablet': Icons.tablet,
    'laptop': Icons.laptop,
    'desktop_windows': Icons.desktop_windows,
    'tv': Icons.tv,
    'watch': Icons.watch,
    'bluetooth': Icons.bluetooth,
    'wifi': Icons.wifi,
    'signal_cellular_4_bar': Icons.signal_cellular_4_bar,
    'battery_full': Icons.battery_full,
    'battery_charging_full': Icons.battery_charging_full,

    // ========== 时间和日历 ==========
    'access_time': Icons.access_time,
    'schedule': Icons.schedule,
    'today': Icons.today,
    'calendar_today': Icons.calendar_today,
    'event': Icons.event,
    'alarm': Icons.alarm,
    'timer': Icons.timer,

    // ========== 地点 ==========
    'location_on': Icons.location_on,
    'location_off': Icons.location_off,
    'map': Icons.map,
    'place': Icons.place,
    'explore': Icons.explore,

    // ========== UI 元素 ==========
    'visibility': Icons.visibility,
    'visibility_off': Icons.visibility_off,
    'lock': Icons.lock,
    'lock_open': Icons.lock_open,
    'star': Icons.star,
    'star_border': Icons.star_border,
    'star_half': Icons.star_half,
    'thumb_up': Icons.thumb_up,
    'thumb_down': Icons.thumb_down,
    'refresh': Icons.refresh,
    'sync': Icons.sync,
    'cached': Icons.cached,

    // ========== 箭头和方向 ==========
    'keyboard_arrow_up': Icons.keyboard_arrow_up,
    'keyboard_arrow_down': Icons.keyboard_arrow_down,
    'keyboard_arrow_left': Icons.keyboard_arrow_left,
    'keyboard_arrow_right': Icons.keyboard_arrow_right,
    'expand_more': Icons.expand_more,
    'expand_less': Icons.expand_less,
    'chevron_left': Icons.chevron_left,
    'chevron_right': Icons.chevron_right,

    // ========== 排序和过滤 ==========
    'sort': Icons.sort,
    'filter_list': Icons.filter_list,
    'sort_by_alpha': Icons.sort_by_alpha,

    // ========== 其他 ==========
    'brightness_high': Icons.brightness_high,
    'brightness_low': Icons.brightness_low,
    'brightness_medium': Icons.brightness_medium,
    'dark_mode': Icons.dark_mode,
    'light_mode': Icons.light_mode,
    'fullscreen': Icons.fullscreen,
    'fullscreen_exit': Icons.fullscreen_exit,
    'zoom_in': Icons.zoom_in,
    'zoom_out': Icons.zoom_out,
    'aspect_ratio': Icons.aspect_ratio,
    'crop': Icons.crop,
    'rotate_left': Icons.rotate_left,
    'rotate_right': Icons.rotate_right,
    'tune': Icons.tune,
    'palette': Icons.palette,
    'color_lens': Icons.color_lens,
    'brush': Icons.brush,
    'gradient': Icons.gradient,
    'format_paint': Icons.format_paint,
    'broken_image': Icons.broken_image,
    'insert_emoticon': Icons.insert_emoticon,
  };

  /// 从名称获取 IconData
  static IconData? fromName(String name) {
    return _iconMap[name];
  }

  /// 从名称获取 IconData，如果不存在则返回默认 icon
  static IconData fromNameOrDefault(String name, [IconData? defaultIcon]) {
    return _iconMap[name] ?? defaultIcon ?? Icons.help_outline;
  }

  /// 检查 icon 名称是否存在
  static bool hasIcon(String name) {
    return _iconMap.containsKey(name);
  }

  /// 获取所有 icon 名称
  static List<String> getAllIconNames() {
    return _iconMap.keys.toList();
  }

  /// 按分类获取 icon
  static Map<String, List<String>> getIconsByCategory() {
    return {
      'Playback': [
        'play_arrow',
        'pause',
        'stop',
        'skip_next',
        'skip_previous',
        'fast_forward',
        'fast_rewind',
        'replay',
        'shuffle',
        'repeat',
        'repeat_one',
      ],
      'Music': [
        'music_note',
        'library_music',
        'album',
        'mic',
        'headset',
        'volume_up',
        'volume_down',
        'volume_off',
        'equalizer',
        'queue_music',
      ],
      'Navigation': [
        'home',
        'search',
        'person',
        'settings',
        'menu',
        'more_vert',
        'arrow_back',
        'close',
        'add',
      ],
      'Media': [
        'favorite',
        'share',
        'download',
        'upload',
        'folder',
        'image',
        'photo',
        'camera',
      ],
      'Edit': [
        'edit',
        'delete',
        'save',
        'undo',
        'redo',
        'copy',
        'cut',
        'paste',
      ],
      'Status': [
        'error',
        'warning',
        'info',
        'help',
        'check_circle',
        'cancel',
      ],
      'UI': [
        'visibility',
        'lock',
        'star',
        'thumb_up',
        'refresh',
        'sync',
      ],
    };
  }

  /// 搜索 icon（模糊匹配）
  static List<String> searchIcons(String query) {
    final lowerQuery = query.toLowerCase();
    return _iconMap.keys
        .where((name) => name.contains(lowerQuery))
        .toList();
  }
}
