import 'package:noramusic/domain/models/song_key.dart';

const _platforms = {'kw', 'kg', 'tx', 'wy', 'mg', 'qs'};
const _fields = [
  'id', 'musicId', 'songId', 'songmid', 'mid', 'hash', 'mediaMid',
  'copyrightId', 'albumId', 'albumMid', 'strMediaMid',
];
const _qualities = ['128k', '320k', 'flac', 'flac24bit'];
final _identifier = RegExp(r'^[A-Za-z0-9_.-]{1,200}$');
final _hash = RegExp(r'^[A-Fa-f0-9]{32}$');

Object? _id(Object? value) {
  if (value is String && _identifier.hasMatch(value)) return value;
  if (value is int && value >= 0 && value <= 9007199254740991) return value;
  return null;
}

/// Keep only public LX identifiers and the hashes of individual audio qualities.
Map<String, dynamic>? readSyncLxBinding(String key, Object? value) {
  if (value is! Map) return null;
  final SongKey song;
  try {
    song = SongKey.parse(key);
  } on FormatException {
    return null;
  }
  final platform = song.sourceCode.value;
  if (!_platforms.contains(platform) ||
      value['songmid'] != song.remoteSongId ||
      !_identifier.hasMatch(song.remoteSongId)) {
    return null;
  }
  final binding = <String, dynamic>{
    for (final field in _fields) field: ?_id(value[field]),
  };
  if (platform == 'kg') {
    final hash = binding['hash'];
    if (hash is! String ||
        !_hash.hasMatch(hash) ||
        hash.toLowerCase() != song.remoteSongId.toLowerCase()) {
      return null;
    }
    if (value['qualityHashes'] case final Map hashes) {
      final valid = {
        for (final quality in _qualities)
          if (hashes[quality] case final String hash when _hash.hasMatch(hash))
            quality: hash,
      };
      if (valid.isNotEmpty) binding['qualityHashes'] = valid;
    }
  }
  return binding;
}

Map<String, dynamic>? projectSyncLxBinding(Map<String, dynamic> track) {
  if (track case {
    'key': final String key,
    'providerPayload': {'musicInfo': final Map info},
  }) {
    final song = SongKey.parse(key);
    if (info['source'] != song.sourceCode.value ||
        _id(info['songmid'])?.toString() != song.remoteSongId) {
      return null;
    }
    final meta = info['meta'] is Map ? info['meta'] as Map : const {};
    final hashes = <String, String>{};
    if (meta['qualitys'] case final List qualities) {
      for (final item in qualities) {
        if (item case {'type': final String quality, 'hash': final String hash}
            when _qualities.contains(quality) && _hash.hasMatch(hash)) {
          hashes[quality] = hash;
        }
      }
    }
    return readSyncLxBinding(key, {
      for (final field in _fields) field: _id(info[field]) ?? _id(meta[field]),
      'songmid': song.remoteSongId,
      'qualityHashes': hashes,
    });
  }
  return null;
}

/// Retain the synchronized fields when this device later edits the collection.
Map<String, dynamic> restoreSyncLxBinding(
  Map<String, dynamic> track,
  Object? bindings,
) {
  if (track['providerPayload'] != null || bindings is! Map) return track;
  if (track case {
    'key': final String key,
    'title': final String title,
    'artistNames': final List artists,
  }) {
    final binding = readSyncLxBinding(key, bindings[key]);
    if (binding == null) return track;
    final song = SongKey.parse(key);
    final hashes = binding['qualityHashes'];
    final qualities = [
      if (hashes is Map)
        for (final quality in _qualities)
          if (hashes[quality] case final String hash)
            {'type': quality, 'hash': hash},
    ];
    return {
      ...track,
      'providerPayload': {
        'fetchedAt': '1970-01-01T00:00:00.000Z',
        'completeness': 'partial',
        'musicInfo': {
          'source': song.sourceCode.value,
          'songmid': song.remoteSongId,
          'name': title,
          'singer': artists.join(' / '),
          for (final field in ['hash', 'strMediaMid'])
            if (binding.containsKey(field)) field: binding[field],
          'meta': {
            'albumName': track['albumTitle'] ?? '',
            for (final field in ['songId', 'albumId', 'albumMid', 'copyrightId', 'hash', 'strMediaMid'])
              if (binding.containsKey(field)) field: binding[field],
            'qualitys': qualities,
            '_qualitys': {for (final quality in qualities) quality['type']: quality},
          },
        },
      },
    };
  }
  return track;
}
