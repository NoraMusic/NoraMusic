import 'package:noramusic/domain/services/theme_file_source.dart';

/// 主题在线链接导入的领域接口。
abstract interface class ThemeLinkSource {
  /// 从公开 HTTPS 地址下载一个 `.noratheme` ZIP 包。
  Future<PickedThemeFile> fetch(Uri uri);
}

/// 主题链接导入失败异常，携带面向用户的错误消息。
class ThemeLinkException implements Exception {
  /// 以 [message] 创建链接导入异常。
  const ThemeLinkException(this.message);

  final String message;

  /// 返回错误消息本身。
  @override
  String toString() => message;
}
