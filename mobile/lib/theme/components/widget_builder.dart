import 'package:flutter/material.dart';
import 'component_context.dart';
import 'material_icon_map.dart';

/// Widget 构建器接口
///
/// 所有自定义 Widget 构建器必须实现此接口
abstract class ThemeWidgetBuilder {
  /// 构建 Widget
  Widget build(ComponentContext context);
}

/// Dart Widget 构建器
///
/// 使用 Dart 代码构建 Widget
class DartWidgetBuilder implements ThemeWidgetBuilder {
  DartWidgetBuilder(this.builder);

  final Widget Function(ComponentContext) builder;

  @override
  Widget build(ComponentContext context) {
    return builder(context);
  }
}

/// 描述式 Widget 构建器
///
/// 从 Map 描述构建 Widget（用于 Lua 集成）
class DescriptiveWidgetBuilder implements ThemeWidgetBuilder {
  DescriptiveWidgetBuilder(this.description, this.factory);

  final Map<String, dynamic> description;
  final WidgetFactory factory;

  @override
  Widget build(ComponentContext context) {
    return factory.createFromDescription(description, context);
  }
}

/// Widget 工厂
///
/// 将 Widget 描述转换为实际的 Flutter Widget
class WidgetFactory {
  WidgetFactory({this.eventCallbackHandler});

  /// 事件回调处理器
  ///
  /// 当 Widget 触发事件时调用此函数
  /// 参数：(callbackRef, eventData)
  final void Function(dynamic callbackRef, Map<String, dynamic> eventData)? eventCallbackHandler;

  /// 从描述创建 Widget
  Widget createFromDescription(
    Map<String, dynamic> desc,
    ComponentContext context,
  ) {
    final type = desc['type'] as String?;
    if (type == null) {
      throw Exception('Widget type is required');
    }

    switch (type) {
      // 布局组件
      case 'Column':
        return _createColumn(desc, context);
      case 'Row':
        return _createRow(desc, context);
      case 'Stack':
        return _createStack(desc, context);
      case 'Container':
        return _createContainer(desc, context);
      case 'Padding':
        return _createPadding(desc, context);
      case 'Center':
        return _createCenter(desc, context);
      case 'Expanded':
        return _createExpanded(desc, context);
      case 'SizedBox':
        return _createSizedBox(desc, context);

      // 基础组件
      case 'Text':
        return _createText(desc, context);
      case 'Icon':
        return _createIcon(desc, context);
      case 'Image':
        return _createImage(desc, context);

      // 交互组件
      case 'InkWell':
        return _createInkWell(desc, context);
      case 'GestureDetector':
        return _createGestureDetector(desc, context);
      case 'IconButton':
        return _createIconButton(desc, context);

      // 装饰组件
      case 'ClipRRect':
        return _createClipRRect(desc, context);
      case 'Opacity':
        return _createOpacity(desc, context);

      default:
        throw Exception('Unknown widget type: $type');
    }
  }

  // ========== 布局组件 ==========

  Widget _createColumn(Map<String, dynamic> desc, ComponentContext context) {
    final children = _createChildren(desc['children'], context);
    final mainAxisAlignment = _parseMainAxisAlignment(desc['mainAxisAlignment']);
    final crossAxisAlignment = _parseCrossAxisAlignment(desc['crossAxisAlignment']);

    return Column(
      mainAxisAlignment: mainAxisAlignment,
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: desc['mainAxisSize'] == 'min' ? MainAxisSize.min : MainAxisSize.max,
      children: children,
    );
  }

  Widget _createRow(Map<String, dynamic> desc, ComponentContext context) {
    final children = _createChildren(desc['children'], context);
    final mainAxisAlignment = _parseMainAxisAlignment(desc['mainAxisAlignment']);
    final crossAxisAlignment = _parseCrossAxisAlignment(desc['crossAxisAlignment']);

    return Row(
      mainAxisAlignment: mainAxisAlignment,
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: desc['mainAxisSize'] == 'min' ? MainAxisSize.min : MainAxisSize.max,
      children: children,
    );
  }

  Widget _createStack(Map<String, dynamic> desc, ComponentContext context) {
    final children = _createChildren(desc['children'], context);
    final alignment = _parseAlignment(desc['alignment']) ?? Alignment.topLeft;

    return Stack(
      alignment: alignment,
      fit: desc['fit'] == 'expand' ? StackFit.expand : StackFit.loose,
      children: children,
    );
  }

  Widget _createContainer(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final padding = _parsePadding(desc['padding']);
    final margin = _parsePadding(desc['margin']);
    final width = (desc['width'] as num?)?.toDouble();
    final height = (desc['height'] as num?)?.toDouble();
    final decoration = _parseDecoration(desc['decoration']);

    return Container(
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      decoration: decoration,
      child: child,
    );
  }

  Widget _createPadding(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final padding = _parsePadding(desc['padding']) ?? const EdgeInsets.all(8.0);

    return Padding(
      padding: padding,
      child: child,
    );
  }

  Widget _createCenter(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    return Center(child: child);
  }

  Widget _createExpanded(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final flex = (desc['flex'] as int?) ?? 1;

    return Expanded(
      flex: flex,
      child: child ?? const SizedBox(),
    );
  }

  Widget _createSizedBox(Map<String, dynamic> desc, ComponentContext context) {
    final width = (desc['width'] as num?)?.toDouble();
    final height = (desc['height'] as num?)?.toDouble();
    final child = _createChild(desc['child'], context);

    return SizedBox(
      width: width,
      height: height,
      child: child,
    );
  }

  // ========== 基础组件 ==========

  Widget _createText(Map<String, dynamic> desc, ComponentContext context) {
    final text = desc['text']?.toString() ?? '';
    final style = _parseTextStyle(desc['style']);
    final maxLines = (desc['maxLines'] as int?);
    final overflow = _parseTextOverflow(desc['overflow']);
    final textAlign = _parseTextAlign(desc['textAlign']);

    return Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }

  Widget _createIcon(Map<String, dynamic> desc, ComponentContext context) {
    final iconName = desc['icon'] as String?;
    final size = (desc['size'] as num?)?.toDouble() ?? 24.0;
    final color = _parseColor(desc['color']);

    final iconData = iconName != null
        ? MaterialIconMap.fromNameOrDefault(iconName, Icons.help_outline)
        : Icons.help_outline;

    return Icon(
      iconData,
      size: size,
      color: color,
    );
  }

  Widget _createImage(Map<String, dynamic> desc, ComponentContext context) {
    final url = desc['url'] as String?;
    final width = (desc['width'] as num?)?.toDouble();
    final height = (desc['height'] as num?)?.toDouble();
    final fit = _parseBoxFit(desc['fit']);

    if (url == null) {
      return const SizedBox();
    }

    // 网络图片或本地资源
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
      );
    } else {
      return Image.asset(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
      );
    }
  }

  // ========== 交互组件 ==========

  Widget _createInkWell(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final onTapCallback = desc['onTap'];

    return InkWell(
      onTap: onTapCallback != null ? () {
        _handleCallback(onTapCallback, {'type': 'tap'});
      } : null,
      child: child,
    );
  }

  Widget _createGestureDetector(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final onTapCallback = desc['onTap'];
    final onDoubleTapCallback = desc['onDoubleTap'];
    final onLongPressCallback = desc['onLongPress'];

    return GestureDetector(
      onTap: onTapCallback != null ? () {
        _handleCallback(onTapCallback, {'type': 'tap'});
      } : null,
      onDoubleTap: onDoubleTapCallback != null ? () {
        _handleCallback(onDoubleTapCallback, {'type': 'doubleTap'});
      } : null,
      onLongPress: onLongPressCallback != null ? () {
        _handleCallback(onLongPressCallback, {'type': 'longPress'});
      } : null,
      child: child,
    );
  }

  Widget _createIconButton(Map<String, dynamic> desc, ComponentContext context) {
    final iconName = desc['icon'] as String?;
    final size = (desc['size'] as num?)?.toDouble() ?? 24.0;
    final color = _parseColor(desc['color']);
    final onTapCallback = desc['onTap'];

    final iconData = iconName != null
        ? MaterialIconMap.fromNameOrDefault(iconName, Icons.help_outline)
        : Icons.help_outline;

    return IconButton(
      icon: Icon(iconData, size: size, color: color),
      onPressed: onTapCallback != null ? () {
        _handleCallback(onTapCallback, {'type': 'pressed'});
      } : null,
    );
  }

  // ========== 装饰组件 ==========

  Widget _createClipRRect(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final borderRadius = (desc['borderRadius'] as num?)?.toDouble() ?? 0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
  }

  Widget _createOpacity(Map<String, dynamic> desc, ComponentContext context) {
    final child = _createChild(desc['child'], context);
    final opacity = (desc['opacity'] as num?)?.toDouble() ?? 1.0;

    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: child,
    );
  }

  // ========== 辅助方法 ==========

  Widget? _createChild(dynamic childDesc, ComponentContext context) {
    if (childDesc == null) return null;
    if (childDesc is! Map<String, dynamic>) return null;
    return createFromDescription(childDesc, context);
  }

  List<Widget> _createChildren(dynamic childrenDesc, ComponentContext context) {
    if (childrenDesc == null) return [];
    if (childrenDesc is! List) return [];

    return childrenDesc
        .whereType<Map<String, dynamic>>()
        .map((desc) => createFromDescription(desc, context))
        .toList();
  }

  MainAxisAlignment _parseMainAxisAlignment(dynamic value) {
    if (value == 'start') return MainAxisAlignment.start;
    if (value == 'end') return MainAxisAlignment.end;
    if (value == 'center') return MainAxisAlignment.center;
    if (value == 'spaceBetween') return MainAxisAlignment.spaceBetween;
    if (value == 'spaceAround') return MainAxisAlignment.spaceAround;
    if (value == 'spaceEvenly') return MainAxisAlignment.spaceEvenly;
    return MainAxisAlignment.start;
  }

  CrossAxisAlignment _parseCrossAxisAlignment(dynamic value) {
    if (value == 'start') return CrossAxisAlignment.start;
    if (value == 'end') return CrossAxisAlignment.end;
    if (value == 'center') return CrossAxisAlignment.center;
    if (value == 'stretch') return CrossAxisAlignment.stretch;
    if (value == 'baseline') return CrossAxisAlignment.baseline;
    return CrossAxisAlignment.center;
  }

  Alignment? _parseAlignment(dynamic value) {
    if (value == 'topLeft') return Alignment.topLeft;
    if (value == 'topCenter') return Alignment.topCenter;
    if (value == 'topRight') return Alignment.topRight;
    if (value == 'centerLeft') return Alignment.centerLeft;
    if (value == 'center') return Alignment.center;
    if (value == 'centerRight') return Alignment.centerRight;
    if (value == 'bottomLeft') return Alignment.bottomLeft;
    if (value == 'bottomCenter') return Alignment.bottomCenter;
    if (value == 'bottomRight') return Alignment.bottomRight;
    return null;
  }

  EdgeInsets? _parsePadding(dynamic value) {
    if (value == null) return null;
    if (value is! Map) return null;

    final all = (value['all'] as num?)?.toDouble();
    if (all != null) return EdgeInsets.all(all);

    final horizontal = (value['horizontal'] as num?)?.toDouble();
    final vertical = (value['vertical'] as num?)?.toDouble();
    if (horizontal != null || vertical != null) {
      return EdgeInsets.symmetric(
        horizontal: horizontal ?? 0,
        vertical: vertical ?? 0,
      );
    }

    final left = (value['left'] as num?)?.toDouble() ?? 0;
    final top = (value['top'] as num?)?.toDouble() ?? 0;
    final right = (value['right'] as num?)?.toDouble() ?? 0;
    final bottom = (value['bottom'] as num?)?.toDouble() ?? 0;

    return EdgeInsets.only(left: left, top: top, right: right, bottom: bottom);
  }

  Decoration? _parseDecoration(dynamic value) {
    if (value == null) return null;
    if (value is! Map) return null;

    final color = _parseColor(value['color']);
    final borderRadius = (value['borderRadius'] as num?)?.toDouble();
    final boxShadow = _parseBoxShadow(value['boxShadow']);

    return BoxDecoration(
      color: color,
      borderRadius: borderRadius != null ? BorderRadius.circular(borderRadius) : null,
      boxShadow: boxShadow != null ? [boxShadow] : null,
    );
  }

  BoxShadow? _parseBoxShadow(dynamic value) {
    if (value == null) return null;
    if (value is! Map) return null;

    final color = _parseColor(value['color']) ?? Colors.black26;
    final offsetX = (value['offsetX'] as num?)?.toDouble() ?? 0;
    final offsetY = (value['offsetY'] as num?)?.toDouble() ?? 0;
    final blurRadius = (value['blurRadius'] as num?)?.toDouble() ?? 0;

    return BoxShadow(
      color: color,
      offset: Offset(offsetX, offsetY),
      blurRadius: blurRadius,
    );
  }

  TextStyle? _parseTextStyle(dynamic value) {
    if (value == null) return null;
    if (value is! Map) return null;

    final fontSize = (value['fontSize'] as num?)?.toDouble();
    final color = _parseColor(value['color']);
    final fontWeight = _parseFontWeight(value['fontWeight']);

    return TextStyle(
      fontSize: fontSize,
      color: color,
      fontWeight: fontWeight,
    );
  }

  FontWeight? _parseFontWeight(dynamic value) {
    if (value == 'bold') return FontWeight.bold;
    if (value == 'normal') return FontWeight.normal;
    if (value == 'w100') return FontWeight.w100;
    if (value == 'w200') return FontWeight.w200;
    if (value == 'w300') return FontWeight.w300;
    if (value == 'w400') return FontWeight.w400;
    if (value == 'w500') return FontWeight.w500;
    if (value == 'w600') return FontWeight.w600;
    if (value == 'w700') return FontWeight.w700;
    if (value == 'w800') return FontWeight.w800;
    if (value == 'w900') return FontWeight.w900;
    return null;
  }

  TextOverflow? _parseTextOverflow(dynamic value) {
    if (value == 'clip') return TextOverflow.clip;
    if (value == 'ellipsis') return TextOverflow.ellipsis;
    if (value == 'fade') return TextOverflow.fade;
    return null;
  }

  TextAlign? _parseTextAlign(dynamic value) {
    if (value == 'left') return TextAlign.left;
    if (value == 'right') return TextAlign.right;
    if (value == 'center') return TextAlign.center;
    if (value == 'justify') return TextAlign.justify;
    return null;
  }

  BoxFit? _parseBoxFit(dynamic value) {
    if (value == 'contain') return BoxFit.contain;
    if (value == 'cover') return BoxFit.cover;
    if (value == 'fill') return BoxFit.fill;
    if (value == 'fitWidth') return BoxFit.fitWidth;
    if (value == 'fitHeight') return BoxFit.fitHeight;
    if (value == 'none') return BoxFit.none;
    if (value == 'scaleDown') return BoxFit.scaleDown;
    return null;
  }

  Color? _parseColor(dynamic value) {
    if (value == null) return null;
    if (value is int) return Color(value);
    if (value is String) {
      final hex = value.replaceFirst('#', '');
      if (hex.length == 6) {
        return Color(int.parse('FF$hex', radix: 16));
      } else if (hex.length == 8) {
        return Color(int.parse(hex, radix: 16));
      }
    }
    return null;
  }

  /// 处理事件回调
  void _handleCallback(dynamic callbackRef, Map<String, dynamic> eventData) {
    if (eventCallbackHandler != null) {
      try {
        eventCallbackHandler!(callbackRef, eventData);
      } catch (e) {
        debugPrint('Error handling callback: $e');
      }
    } else {
      debugPrint('Event triggered but no handler set: $callbackRef');
    }
  }
}
