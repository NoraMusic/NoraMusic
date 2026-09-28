import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';

final trackMatchCacheProvider = Provider<TrackMatchCache>(
  (ref) => PersistentTrackMatchCache(ref.watch(libraryPersistenceProvider)),
);

final sourceSwitchCoordinatorProvider = Provider(
  (ref) => SourceSwitchCoordinator(
    catalog: ref.watch(musicCatalogRepositoryProvider),
    resolver: ref.watch(trackResolverProvider),
    matches: ref.watch(trackMatchCacheProvider),
  ),
);

final class PersistentTrackMatchCache implements TrackMatchCache {
  PersistentTrackMatchCache(this.persistence)
    : _entries = persistence.read(documentKey) ?? {};
  static const documentKey = 'track-source-matches';
  final LibraryPersistence persistence;
  final Map<String, dynamic> _entries;

  String _metadata(Track track) => jsonEncode([
    track.title,
    track.artists.map((a) => a.name).toList(),
    track.duration?.inMilliseconds,
    track.metadataVersion,
  ]);

  @override
  Track? get(Track original) {
    final raw = _entries[original.key.toString()];
    if (raw == null) return null;
    try {
      if (raw is! Map || raw['metadata'] != _metadata(original)) {
        forget(original);
        return null;
      }
      final track = restoreLibraryTrack(
        Map<String, dynamic>.from(raw['track'] as Map),
      );
      if (track.providerPayload != null) return track;
    } catch (_) {
      // A bad optional match must not prevent access to the user's library.
    }
    forget(original);
    return null;
  }

  @override
  void remember(Track original, Track resource) {
    _entries[original.key.toString()] = {
      'metadata': _metadata(original),
      'track': storeLibraryTrack(resource),
    };
    _save();
  }

  @override
  void forget(Track original) {
    if (_entries.remove(original.key.toString()) != null) _save();
  }

  void _save() {
    unawaited(
      persistence.write(documentKey, _entries).catchError((Object _) {}),
    );
  }
}
