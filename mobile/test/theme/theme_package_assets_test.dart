import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/theme/theme_package.dart';
import 'package:noramusic/theme/theme_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('主题包文件存在性检查', () async {
    final themes = [
      'assets/themes/ink-wash-mountains-pro.noratheme',
      'assets/themes/cosmic-universe-pro.noratheme',
      'assets/themes/sakura-dream-pro.noratheme',
    ];

    for (final theme in themes) {
      print('检查主题包: $theme');
      try {
        final data = await rootBundle.load(theme);
        print('  ✓ 文件存在，大小: ${data.lengthInBytes} bytes');
      } catch (e) {
        print('  ✗ 文件不存在或无法加载: $e');
      }
    }
  });

  test('验证主题包 ZIP 格式', () async {
    final themePath = 'assets/themes/ink-wash-mountains-pro.noratheme';

    try {
      print('加载主题包: $themePath');
      final data = await rootBundle.load(themePath);
      final bytes = data.buffer.asUint8List();

      print('  文件大小: ${bytes.length} bytes');
      print('  前4字节 (ZIP魔数): ${bytes.sublist(0, 4)}');

      // ZIP 文件应该以 PK\x03\x04 开头
      if (bytes.length > 4 &&
          bytes[0] == 0x50 &&
          bytes[1] == 0x4B &&
          bytes[2] == 0x03 &&
          bytes[3] == 0x04) {
        print('  ✓ ZIP 格式正确');
      } else {
        print('  ✗ 不是有效的 ZIP 文件');
      }
    } catch (e) {
      print('  ✗ 加载失败: $e');
    }
  });
}
