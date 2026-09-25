import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/routing/route_pages.dart';

/// 设置/账号域共享组件套件,还原 prototype/android-prototype 深色风格。
/// 全部颜色取自 [NoraThemeExtension],明暗主题通用。
///
/// 包含:子页脚手架 [SubPageScaffold]/[SubPageTop]、面板卡片 [PanelCard]、
/// 提示条 [NoticeBar]、开关行 [ToggleRow]、入口行 [EntryRow]、
/// 胶囊选择器 [ChipSelector]、小胶囊按钮 [MiniPillButton]、滑杆 [NoraSlider]、
/// 确认弹窗 [showNoraConfirmDialog]、状态点 [StatusDot]、进度条 [ProgressLine]。

/// 设置/账号域子页脚手架:渐变背景 + SafeArea + 顶栏(圆形返回按钮 + 居中标题)。
///
/// 默认以 ListView 承载内容,padding 为 fromLTRB(18, 8, 18, 190),
/// 190 的底部留白用于避开悬浮导航条/迷你播放器。
/// 传 [slivers] 则改用 CustomScrollView(顶栏自动作为首个 sliver),
/// 供需要 Sliver 布局的页面使用;需要完全自定义滚动的页面(如 AI 助手)
/// 可直接使用 [SubPageTop]。
class SubPageScaffold extends StatelessWidget {
  const SubPageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.backFallback = '/settings',
    this.bottomPadding = 190,
  }) : slivers = null;

  /// Sliver 版本:顶栏之后追加 [slivers]。
  const SubPageScaffold.slivers({
    super.key,
    required this.title,
    required this.slivers,
    this.trailing,
    this.backFallback = '/settings',
    this.bottomPadding = 190,
  }) : child = null;

  final String title;

  /// 顶栏右侧组件;缺省为 38px 占位以保证标题居中。
  final Widget? trailing;

  /// 无法 pop 时的回退路径,见 [routeBack]。
  final String backFallback;

  /// 内容底部留白,默认 190 以避开悬浮导航条。
  final double bottomPadding;

  /// ListView 版本的页面内容(顶栏之后)。
  final Widget? child;

  /// CustomScrollView 版本的追加 slivers。
  final List<Widget>? slivers;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final top = SubPageTop(
      title: title,
      trailing: trailing,
      backFallback: backFallback,
    );
    final Widget body;
    if (slivers != null) {
      body = CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: top,
            ),
          ),
          ...slivers!,
          SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
        ],
      );
    } else {
      body = ListView(
        padding: EdgeInsets.fromLTRB(18, 8, 18, bottomPadding),
        children: [top, ?child],
      );
    }
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: SafeArea(child: body),
      ),
    );
  }
}

/// 子页顶栏:38×38 圆形 surface 返回按钮 + 居中 15px w700 标题 + 右侧
/// [trailing] 或 38px 占位。返回逻辑为 [routeBack](context, [backFallback])。
class SubPageTop extends StatelessWidget {
  const SubPageTop({
    super.key,
    required this.title,
    this.trailing,
    this.backFallback = '/settings',
  });

  final String title;
  final Widget? trailing;
  final String backFallback;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: '返回',
            child: Tooltip(
              message: '返回',
              child: GestureDetector(
                onTap: () => routeBack(context, backFallback),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: ext.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: ext.border),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.arrow_back_ios_new,
                    size: 16,
                    color: ext.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          SizedBox(width: 38, child: Center(child: trailing)),
        ],
      ),
    );
  }
}

/// 面板卡片,对应原型 CardBox:surface 底 + 1px border + 16 圆角 + 卡片阴影。
class PanelCard extends StatelessWidget {
  const PanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    Widget card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: child,
    );
    if (onTap != null) {
      card = Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: NoraRadii.medium,
          child: card,
        ),
      );
    }
    return card;
  }
}

/// 提示条语义类型,决定主色:info=accent、warn=warning、ok=success。
enum NoticeBarKind { info, warn, ok }

/// 提示条:圆角 10,主色 8% 底 + 25% 边框,13px 文字。
class NoticeBar extends StatelessWidget {
  const NoticeBar({
    super.key,
    required this.text,
    this.kind = NoticeBarKind.info,
    this.icon,
    this.trailing,
    this.onTap,
  });

  final NoticeBarKind kind;
  final IconData? icon;
  final String text;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final color = switch (kind) {
      NoticeBarKind.info => ext.accent,
      NoticeBarKind.warn => ext.warning,
      NoticeBarKind.ok => ext.success,
    };
    final defaultIcon = switch (kind) {
      NoticeBarKind.info => Icons.info_outline,
      NoticeBarKind.warn => Icons.warning_amber_rounded,
      NoticeBarKind.ok => Icons.check_circle_outline,
    };
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon ?? defaultIcon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: ext.textPrimary, height: 1.4),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: content,
      ),
    );
  }
}

/// 开关行:14.5 w600 标题 + 11.5 text2 描述 + 右侧 Switch(accent 高亮)。
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.enabled = true,
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: enabled ? ext.textPrimary : ext.textSecondary,
                  ),
                ),
                if (description != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    description!,
                    style: TextStyle(fontSize: 11.5, color: ext.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            onChanged: enabled ? onChanged : null,
            activeThumbColor: Colors.white,
            activeTrackColor: ext.accent,
          ),
        ],
      ),
    );
  }
}

/// 功能入口行:42px [GradientIcon] + 15px w600 标题(可带 [NoraBadge])
/// + 12px text2 副标题 + chevron_right;PanelCard 容器,margin bottom 10。
class EntryRow extends StatelessWidget {
  const EntryRow({
    super.key,
    required this.icon,
    required this.title,
    this.colors,
    this.subtitle,
    this.badge,
    this.onTap,
    this.showChevron = true,
  });

  /// 渐变图标配色,缺省为 accent → accentSecondary。
  final List<Color>? colors;
  final IconData icon;
  final String title;
  final String? subtitle;

  /// 标题右侧徽章,通常为 [NoraBadge]。
  final Widget? badge;
  final VoidCallback? onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return PanelCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Row(
        children: [
          GradientIcon(
            colors: colors ?? [ext.accent, ext.accentSecondary],
            child: Icon(icon, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ext.textPrimary,
                        ),
                      ),
                    ),
                    if (badge != null) ...[const SizedBox(width: 6), badge!],
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: ext.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (showChevron)
            Icon(Icons.chevron_right, size: 18, color: ext.textSecondary),
        ],
      ),
    );
  }
}

/// 胶囊选择器:选中项为 accent 渐变底 + 白字 + 阴影,
/// 未选项为 surfaceVariant 底 + text2 字。
class ChipSelector<T> extends StatelessWidget {
  const ChipSelector({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  /// 选项列表,record 为 (值, 文案)。
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in options)
          _Chip(
            label: label,
            active: value == selected,
            onTap: enabled ? () => onChanged(value) : null,
            ext: ext,
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.active,
    required this.onTap,
    required this.ext,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;
  final NoraThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(colors: [ext.accent, ext.accentSecondary])
                : null,
            color: active ? null : ext.surfaceVariant,
            borderRadius: NoraRadii.full,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: ext.accent.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : ext.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 小胶囊按钮:surfaceVariant 底,11px w700 文字;
/// [danger] 时 error 色文字,[warn] 时 warning 色文字。
class MiniPillButton extends StatelessWidget {
  const MiniPillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.danger = false,
    this.warn = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final fg = danger
        ? ext.error
        : warn
        ? ext.warning
        : ext.textPrimary;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: NoraRadii.full,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: ext.surfaceVariant,
            borderRadius: NoraRadii.full,
            border: Border.all(color: ext.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// 标签滑杆:可选标签行(左标题右值) + Slider
///(track 高 4、active accent、inactive surfaceVariant、白色 thumb)。
class NoraSlider extends StatelessWidget {
  const NoraSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.label,
    this.valueText,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String? label;

  /// 右侧值文案,缺省显示 [value] 的原始字符串。
  final String? valueText;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                ),
                Text(
                  valueText ?? value.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ext.accent,
                  ),
                ),
              ],
            ),
          ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: ext.accent,
            inactiveTrackColor: ext.surfaceVariant,
            thumbColor: Colors.white,
            overlayColor: ext.accent.withValues(alpha: 0.12),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// 确认弹窗:surface 深色背景、圆角 22,TextButton 取消 +
/// FilledButton 确认([danger] 时 error 色)。返回 true=确认,false=取消,
/// null=点击外部关闭。
Future<bool?> showNoraConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String okText = '确定',
  String cancelText = '取消',
  bool danger = false,
}) {
  final ext = NoraThemeExtension.of(context);
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: isDark ? NoraColors.glassDark : NoraColors.surfaceLight,
      shape: const RoundedRectangleBorder(borderRadius: NoraRadii.large),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: ext.textPrimary,
        ),
      ),
      content: Text(
        message,
        style: TextStyle(fontSize: 13, color: ext.textSecondary, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelText),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: danger ? ext.error : ext.accent,
            minimumSize: const Size(72, 40),
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(okText),
        ),
      ],
    ),
  );
}

/// 状态点:9px 圆点,[glow] 时带同色辉光。
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color, this.glow = true});

  final Color color;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: glow
            ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 6)]
            : null,
      ),
    );
  }
}

/// 进度条:4px 高 accent 渐变,两端圆角;[value] 为 null 时 indeterminate。
class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, this.value});

  /// 0..1;null 表示不确定进度。
  final double? value;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final v = value;
    if (v == null) {
      return LinearProgressIndicator(
        minHeight: 4,
        borderRadius: NoraRadii.full,
        color: ext.accent,
        backgroundColor: ext.surfaceVariant,
      );
    }
    return Semantics(
      label: '进度',
      value: '${(v.clamp(0.0, 1.0) * 100).round()}%',
      child: ClipRRect(
        borderRadius: NoraRadii.full,
        child: Container(
          height: 4,
          color: ext.surfaceVariant,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
