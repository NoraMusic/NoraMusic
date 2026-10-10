import 'dart:typed_data';

import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 一次主题文件选择的结果。
///
/// 与 `PickedScript` 同构:**选择层只负责把字节拿回来**,
/// 校验与解析是 [ThemeBundleCodec] 的事。
class PickedThemeFile {
  /// 以文件名与原始字节创建一次主题文件选择结果。
  const PickedThemeFile({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;

  /// 兼容旧调用方的文本视图。当前设置页导入链路只接受 ZIP 字节，
  /// 不再使用此 getter 解析 JSON。
  String get text => String.fromCharCodes(bytes);
}

/// 主题文件来源。
///
/// 领域侧只声明「能选一个主题文件」,不关心是系统文件选择器、二维码
/// 扫描还是剪贴板 —— 未来接在线商店时新增一个实现即可,页面不用改。
abstract interface class ThemeFileSource {
  /// 让用户选一个 `.noratheme` ZIP 文件。用户取消时返回 null。
  ///
  /// 超限、读不动等失败一律抛 [NoraThemeBundleException]。
  Future<PickedThemeFile?> pick();
}
