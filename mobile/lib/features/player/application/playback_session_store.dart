import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/domain/playback_session.dart';

final playbackSessionStoreProvider = Provider((ref) {
  final store = PlaybackSessionStore(ref.read(libraryPersistenceProvider));
  ref.onDispose(store.dispose);
  return store;
});

/// 随播放变化写盘，不依赖操作系统在进程被结束前提供退出回调。
class PlaybackSessionStore extends ChangeNotifier {
  PlaybackSessionStore(this.persistence) {
    final saved = persistence.read(documentId);
    if (saved != null) {
      try {
        session = PlaybackSession.fromJson(saved);
      } on Object {
        // 损坏的播放记录不阻断曲库启动；用户下一次操作会生成新记录。
      }
    }
  }

  static const documentId = 'playback-session';
  final LibraryPersistence persistence;
  PlaybackSession? session;

  Future<void> save(PlaybackSession value) {
    session = value;
    final write = persistence.write(documentId, value.toJson());
    notifyListeners();
    return write;
  }

  Future<void> flush() => persistence.flush();
}
