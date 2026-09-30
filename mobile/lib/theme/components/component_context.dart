import 'package:flutter/material.dart';
import 'package:noramusic/theme/scripting/theme_context.dart';
import 'package:noramusic/theme/scripting/playback_state_provider.dart';
import 'package:noramusic/theme/scripting/audio_data_provider.dart' as audio_provider;
import 'package:noramusic/theme/scripting/system_info_provider.dart' as system_provider;

/// 组件上下文
///
/// 为自定义组件提供访问 Flutter 和主题系统的能力
class ComponentContext {
  ComponentContext({
    required this.flutterContext,
    required this.themeContext,
    required this.props,
    this.componentId,
  });

  /// Flutter BuildContext
  final BuildContext flutterContext;

  /// 主题上下文
  final ThemeContext themeContext;

  /// 组件属性
  final Map<String, dynamic> props;

  /// 组件 ID（可选）
  final String? componentId;

  // ========== Props 访问 ==========

  /// 获取可选 Prop
  T? getProp<T>(String key) {
    final value = props[key];
    if (value == null) return null;

    if (value is T) {
      return value;
    }

    // 尝试类型转换
    try {
      if (T == int && value is num) {
        return value.toInt() as T;
      } else if (T == double && value is num) {
        return value.toDouble() as T;
      } else if (T == String) {
        return value.toString() as T;
      }
    } catch (e) {
      debugPrint('⚠️ Failed to convert prop $key to $T: $e');
    }

    return null;
  }

  /// 获取必需 Prop（不存在则抛出异常）
  T getRequiredProp<T>(String key) {
    final value = getProp<T>(key);
    if (value == null) {
      throw Exception(
        'Required prop "$key" not found or has wrong type for component "$componentId"',
      );
    }
    return value;
  }

  /// 获取 Prop 或返回默认值
  T getPropOrDefault<T>(String key, T defaultValue) {
    return getProp<T>(key) ?? defaultValue;
  }

  /// 检查 Prop 是否存在
  bool hasProp(String key) {
    return props.containsKey(key);
  }

  /// 获取所有 Props
  Map<String, dynamic> getAllProps() {
    return Map.unmodifiable(props);
  }

  // ========== Flutter 上下文访问 ==========

  /// 主题数据
  ThemeData get theme => Theme.of(flutterContext);

  /// 屏幕尺寸
  Size get screenSize => MediaQuery.of(flutterContext).size;

  /// 屏幕宽度
  double get screenWidth => screenSize.width;

  /// 屏幕高度
  double get screenHeight => screenSize.height;

  /// 是否暗黑模式
  bool get isDarkMode => theme.brightness == Brightness.dark;

  /// 颜色方案
  ColorScheme get colorScheme => theme.colorScheme;

  /// 文本主题
  TextTheme get textTheme => theme.textTheme;

  // ========== 导航 ==========

  /// 导航到新页面
  Future<T?> push<T>(Widget page) {
    return Navigator.of(flutterContext).push<T>(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  /// 替换当前页面
  Future<T?> pushReplacement<T, TO>(Widget page) {
    return Navigator.of(flutterContext).pushReplacement<T, TO>(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  /// 返回上一页
  void pop<T>([T? result]) {
    Navigator.of(flutterContext).pop(result);
  }

  /// 是否可以返回
  bool get canPop => Navigator.of(flutterContext).canPop();

  // ========== 主题上下文访问 ==========

  /// 音频数据提供者
  audio_provider.AudioDataProvider get audio => themeContext.audio;

  /// 播放状态提供者
  PlaybackStateProvider get playback => themeContext.playback;

  /// 系统信息提供者
  system_provider.SystemInfoProvider get system => themeContext.system;

  // ========== SnackBar 和对话框 ==========

  /// 显示 SnackBar
  void showSnackBar(String message, {Duration duration = const Duration(seconds: 2)}) {
    ScaffoldMessenger.of(flutterContext).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
      ),
    );
  }

  /// 显示对话框
  Future<T?> showDialogWidget<T>(Widget dialog) {
    return showDialog<T>(
      context: flutterContext,
      builder: (_) => dialog,
    );
  }

  /// 显示确认对话框
  Future<bool?> showConfirmDialog({
    required String title,
    required String content,
    String confirmText = 'Confirm',
    String cancelText = 'Cancel',
  }) {
    return showDialog<bool>(
      context: flutterContext,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => pop(false),
            child: Text(cancelText),
          ),
          TextButton(
            onPressed: () => pop(true),
            child: Text(confirmText),
          ),
        ],
      ),
    );
  }

  // ========== 调试 ==========

  @override
  String toString() {
    return 'ComponentContext('
        'componentId: $componentId, '
        'props: ${props.keys.toList()}, '
        'screenSize: $screenSize'
        ')';
  }

  /// 打印调试信息
  void debug() {
    debugPrint('========== ComponentContext Debug ==========');
    debugPrint('Component ID: $componentId');
    debugPrint('Props:');
    props.forEach((key, value) {
      debugPrint('  $key: $value (${value.runtimeType})');
    });
    debugPrint('Screen Size: $screenSize');
    debugPrint('Dark Mode: $isDarkMode');
    debugPrint('===========================================');
  }
}

/// 组件上下文构建器
///
/// 用于创建 ComponentContext 的辅助类
class ComponentContextBuilder {
  BuildContext? _flutterContext;
  ThemeContext? _themeContext;
  final Map<String, dynamic> _props = {};
  String? _componentId;

  /// 设置 Flutter 上下文
  ComponentContextBuilder withFlutterContext(BuildContext context) {
    _flutterContext = context;
    return this;
  }

  /// 设置主题上下文
  ComponentContextBuilder withThemeContext(ThemeContext context) {
    _themeContext = context;
    return this;
  }

  /// 设置组件 ID
  ComponentContextBuilder withComponentId(String id) {
    _componentId = id;
    return this;
  }

  /// 添加单个 Prop
  ComponentContextBuilder withProp(String key, dynamic value) {
    _props[key] = value;
    return this;
  }

  /// 批量添加 Props
  ComponentContextBuilder withProps(Map<String, dynamic> props) {
    _props.addAll(props);
    return this;
  }

  /// 构建 ComponentContext
  ComponentContext build() {
    if (_flutterContext == null) {
      throw Exception('Flutter context is required');
    }
    if (_themeContext == null) {
      throw Exception('Theme context is required');
    }

    return ComponentContext(
      flutterContext: _flutterContext!,
      themeContext: _themeContext!,
      props: Map.unmodifiable(_props),
      componentId: _componentId,
    );
  }
}
