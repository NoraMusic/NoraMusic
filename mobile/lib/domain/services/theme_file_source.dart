import 'dart:typed_data';

import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 一次主题文件选择的结果。
///
/// 与 `PickedScript` 同构:**选择层只负责把字节拿回来**,
/// 校验与解析是 [ThemeBundleCodec] 的事。
class PickedThemeFile {
  const PickedThemeFile({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;

  /// 按 UTF-8 解码。主题包是纯文本 JSON,非法字节序列由 [ThemeBundleCodec]
  /// 报成「不是合法的 JSON」,不在这里单独报错。
  String get text => String.fromCharCodes(bytes);
}

/// 主题文件来源。
///
/// 领域侧只声明「能选一个主题文件」,不关心是系统文件选择器、二维码
/// 扫描还是剪贴板 —— 未来接在线商店时新增一个实现即可,页面不用改。
abstract interface class ThemeFileSource {
  /// 让用户选一个 `.noratheme` 文件。用户取消时返回 null。
  ///
  /// 超限、读不动等失败一律抛 [NoraThemeBundleException]。
  Future<PickedThemeFile?> pick();
}
