import 'package:flutter/material.dart';

// 全局弹层注册表:各批次在 index.dart 中注册,屏幕通过 openSheet(context, 'name') 打开。
// 每个 builder 内部自行调用 showAppSheet(自定义标题/高度/内容/交互)。
final sheetBuilders = <String, void Function(BuildContext context)>{};

void openSheet(BuildContext context, String name) {
  final b = sheetBuilders[name];
  if (b != null) b(context);
}
