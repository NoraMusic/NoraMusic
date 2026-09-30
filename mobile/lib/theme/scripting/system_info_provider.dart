import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 系统信息提供者
///
/// 提供系统级别的信息，如时间、屏幕尺寸、设备信息等。
/// 主题脚本可以使用这些信息实现自适应效果。
abstract class SystemInfoProvider {
  // ========== 时间信息 ==========

  /// 当前系统时间
  DateTime get time;

  /// 当前时间的毫秒时间戳
  int get timestamp;

  /// 应用启动以来的时间（秒）
  ///
  /// 可用于动画和时间驱动的效果
  double get elapsedTime;

  // ========== 屏幕信息 ==========

  /// 屏幕物理尺寸（像素）
  ui.Size get screenSize;

  /// 屏幕逻辑尺寸（dp）
  Size get logicalScreenSize;

  /// 设备像素比
  ///
  /// 物理像素 / 逻辑像素
  double get devicePixelRatio;

  /// 屏幕宽度（逻辑像素）
  double get screenWidth;

  /// 屏幕高度（逻辑像素）
  double get screenHeight;

  /// 屏幕宽高比
  double get aspectRatio;

  // ========== 安全区域 ==========

  /// 安全区域内边距
  ///
  /// 避开刘海、圆角等区域
  EdgeInsets get safeAreaInsets;

  /// 顶部安全区域高度
  double get statusBarHeight;

  /// 底部安全区域高度
  double get navigationBarHeight;

  // ========== 主题和外观 ==========

  /// 系统亮度模式
  ///
  /// 亮色模式或暗色模式
  Brightness get brightness;

  /// 是否为暗色模式
  bool get isDarkMode;

  /// 是否为亮色模式
  bool get isLightMode;

  // ========== 设备信息 ==========

  /// 平台类型
  TargetPlatform get platform;

  /// 是否为 Android
  bool get isAndroid;

  /// 是否为 iOS
  bool get isIOS;

  /// 是否为 Web
  bool get isWeb;

  /// 是否为桌面平台（Windows、macOS、Linux）
  bool get isDesktop;

  /// 是否为移动平台（Android、iOS）
  bool get isMobile;

  // ========== 性能信息 ==========

  /// 当前帧率（FPS）
  ///
  /// 如果无法获取则为 null
  double? get fps;

  /// 是否启用性能模式
  ///
  /// 低端设备可能需要降低视觉效果
  bool get isPerformanceMode;

  // ========== 区域设置 ==========

  /// 当前语言代码（例如 'zh', 'en'）
  String get languageCode;

  /// 当前区域代码（例如 'CN', 'US'）
  String? get countryCode;

  /// 完整的语言区域标识（例如 'zh_CN', 'en_US'）
  String get locale;

  /// 是否为 24 小时制
  bool get is24HourFormat;
}

/// 系统信息提供者的实现
class SystemInfoProviderImpl implements SystemInfoProvider {
  SystemInfoProviderImpl({
    required this.startTime,
  });

  /// 应用启动时间
  final DateTime startTime;

  @override
  DateTime get time => DateTime.now();

  @override
  int get timestamp => DateTime.now().millisecondsSinceEpoch;

  @override
  double get elapsedTime {
    return DateTime.now().difference(startTime).inMilliseconds / 1000.0;
  }

  @override
  ui.Size get screenSize {
    return WidgetsBinding.instance.window.physicalSize;
  }

  @override
  Size get logicalScreenSize {
    final physical = screenSize;
    final ratio = devicePixelRatio;
    return Size(physical.width / ratio, physical.height / ratio);
  }

  @override
  double get devicePixelRatio {
    return WidgetsBinding.instance.window.devicePixelRatio;
  }

  @override
  double get screenWidth => logicalScreenSize.width;

  @override
  double get screenHeight => logicalScreenSize.height;

  @override
  double get aspectRatio => screenWidth / screenHeight;

  @override
  EdgeInsets get safeAreaInsets {
    final padding = WidgetsBinding.instance.window.padding;
    final ratio = devicePixelRatio;
    return EdgeInsets.fromLTRB(
      padding.left / ratio,
      padding.top / ratio,
      padding.right / ratio,
      padding.bottom / ratio,
    );
  }

  @override
  double get statusBarHeight => safeAreaInsets.top;

  @override
  double get navigationBarHeight => safeAreaInsets.bottom;

  @override
  Brightness get brightness {
    return WidgetsBinding.instance.window.platformBrightness;
  }

  @override
  bool get isDarkMode => brightness == Brightness.dark;

  @override
  bool get isLightMode => brightness == Brightness.light;

  @override
  TargetPlatform get platform => defaultTargetPlatform;

  @override
  bool get isAndroid => platform == TargetPlatform.android;

  @override
  bool get isIOS => platform == TargetPlatform.iOS;

  @override
  bool get isWeb => kIsWeb;

  @override
  bool get isDesktop =>
      platform == TargetPlatform.windows ||
      platform == TargetPlatform.macOS ||
      platform == TargetPlatform.linux;

  @override
  bool get isMobile => isAndroid || isIOS;

  @override
  double? get fps {
    // TODO: 实现 FPS 监控
    // 可以通过 SchedulerBinding.instance.addTimingsCallback 实现
    return null;
  }

  @override
  bool get isPerformanceMode {
    // TODO: 根据设备性能自动检测
    // 可以根据内存、CPU、FPS 等指标判断
    return false;
  }

  @override
  String get languageCode {
    return WidgetsBinding.instance.window.locale.languageCode;
  }

  @override
  String? get countryCode {
    return WidgetsBinding.instance.window.locale.countryCode;
  }

  @override
  String get locale {
    final loc = WidgetsBinding.instance.window.locale;
    return loc.countryCode != null
        ? '${loc.languageCode}_${loc.countryCode}'
        : loc.languageCode;
  }

  @override
  bool get is24HourFormat {
    // TODO: 检测系统时间格式设置
    // MediaQuery.of(context).alwaysUse24HourFormat 需要 context
    return true; // 默认 24 小时制
  }
}

/// 系统信息提供者的空实现
class NullSystemInfoProvider implements SystemInfoProvider {
  const NullSystemInfoProvider();

  @override
  DateTime get time => DateTime.now();

  @override
  int get timestamp => DateTime.now().millisecondsSinceEpoch;

  @override
  double get elapsedTime => 0.0;

  @override
  ui.Size get screenSize => const ui.Size(375, 812);

  @override
  Size get logicalScreenSize => const Size(375, 812);

  @override
  double get devicePixelRatio => 2.0;

  @override
  double get screenWidth => 375;

  @override
  double get screenHeight => 812;

  @override
  double get aspectRatio => 375 / 812;

  @override
  EdgeInsets get safeAreaInsets => EdgeInsets.zero;

  @override
  double get statusBarHeight => 0.0;

  @override
  double get navigationBarHeight => 0.0;

  @override
  Brightness get brightness => Brightness.light;

  @override
  bool get isDarkMode => false;

  @override
  bool get isLightMode => true;

  @override
  TargetPlatform get platform => defaultTargetPlatform;

  @override
  bool get isAndroid => false;

  @override
  bool get isIOS => false;

  @override
  bool get isWeb => false;

  @override
  bool get isDesktop => false;

  @override
  bool get isMobile => false;

  @override
  double? get fps => null;

  @override
  bool get isPerformanceMode => false;

  @override
  String get languageCode => 'en';

  @override
  String? get countryCode => 'US';

  @override
  String get locale => 'en_US';

  @override
  bool get is24HourFormat => true;
}
