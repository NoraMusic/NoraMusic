import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';

void main() {
  test(
    'skips invalid, empty and numeric candidates including nested values',
    () {
      expect(
        CatalogCoverParser.first([
          '',
          '0',
          12345,
          'not an image',
          {'url': '', 'picUrl': 'https://user:pass@img.test/a.jpg'},
          {'url': 'https://img.test/a.jpg?token=secret'},
          {'src': '//img.test/{size}/a.jpg'},
        ]).toString(),
        'https://img.test/400/a.jpg',
      );
    },
  );

  test('normalizes all platform addresses without upgrading Kuwo HTTP', () {
    for (final source in ['wy', 'kg', 'tx', 'mg']) {
      expect(
        CatalogCoverParser.parse(
          ' http://img.test/a.jpg ',
          source: SourceCode(source),
        )!.scheme,
        'https',
      );
    }
    for (final value in [
      'http://img1.kwcdn.kuwo.cn/a.jpg',
      '//img1.kwcdn.kuwo.cn/a.jpg',
      'img1.kwcdn.kuwo.cn/a.jpg',
    ]) {
      expect(
        CatalogCoverParser.parse(value, source: SourceCode.kw).toString(),
        'http://img1.kwcdn.kuwo.cn/a.jpg',
      );
    }
  });

  test('saved Kuwo artwork keeps HTTP even after losing source metadata', () {
    for (final source in [null, SourceCode.local]) {
      expect(
        CatalogCoverParser.parse(
          'http://img1.kwcdn.kuwo.cn/a.jpg',
          source: source,
        ).toString(),
        'http://img1.kwcdn.kuwo.cn/a.jpg',
      );
    }
  });

  test('Migu protocol-relative and root-relative images remain distinct', () {
    expect(
      CatalogCoverParser.parse(
        '//img.test/a.jpg',
        source: SourceCode('mg'),
      ).toString(),
      'https://img.test/a.jpg',
    );
    expect(
      CatalogCoverParser.parse('/a.jpg', source: SourceCode('mg')).toString(),
      'https://d.musicapp.migu.cn/a.jpg',
    );
  });

  test(
    'does not invent URLs from provider image IDs or relative fragments',
    () {
      for (final value in [null, 12345, '12345', '/123/a.jpg', '120/a.jpg']) {
        expect(CatalogCoverParser.parse(value), isNull);
        expect(CatalogCoverParser.parse(value, source: SourceCode.kw), isNull);
      }
    },
  );

  test('rejects private credentials and non-image URI schemes', () {
    for (final value in [
      'file:///tmp/a.jpg',
      'data:image/png;base64,AA==',
      'https://user:password@img.test/a.jpg',
      'https://img.test/a.jpg?api_key=value',
      'https://img.test/a.jpg?Authorization=value',
    ]) {
      expect(CatalogCoverParser.parse(value), isNull);
    }
  });
}
