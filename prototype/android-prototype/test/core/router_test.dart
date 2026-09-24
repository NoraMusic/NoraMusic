import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/router.dart';
import 'package:noramusic/data/mock_data.dart';

void main() {
  test('back restores the arguments of each route entry', () {
    final router = AppRouter();
    addTearDown(router.dispose);
    final first = ARTIST_ALBUMS[0];
    final second = ARTIST_ALBUMS[1];
    router.go('artist', arguments: '周杰伦');
    router.go('album', arguments: first);
    router.go('artist', arguments: '陈奕迅');
    router.go('album', arguments: second);
    router.back();
    expect(router.arguments, '陈奕迅');
    router.back();
    expect(router.arguments, same(first));
    router.back();
    expect(router.arguments, '周杰伦');
    router.back();
    expect(router.current, 'discover');
    expect(router.canGoBack, isFalse);
  });

  test('same screen with different arguments is a separate route', () {
    final router = AppRouter();
    addTearDown(router.dispose);
    router.go('pl-user', arguments: 'first');
    router.go('pl-user', arguments: 'second');
    router.back();
    expect(router.arguments, 'first');
  });

  test('switching tabs clears detail arguments and back stack', () {
    final router = AppRouter();
    addTearDown(router.dispose);
    router.go('artist', arguments: '周杰伦');
    router.goTab('library');
    expect(router.current, 'library');
    expect(router.arguments, isNull);
    expect(router.canGoBack, isFalse);
    expect(router.activeTab, 'library');
  });
}
