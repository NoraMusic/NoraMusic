import 'package:noramusic/domain/services/theme_file_source.dart';

/// 主题在线链接导入的领域接口。
abstract interface class ThemeLinkSource {
  /// 从公开 HTTPS 地址下载一个 `.noratheme` ZIP 包。
  Future<PickedThemeFile> fetch(Uri uri);
}

class ThemeLinkException implements Exception {
  const ThemeLinkException(this.message);

  final String message;

  @override
  String toString() => message;
}
