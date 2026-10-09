import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/agent/application/agent_track_matching.dart';
import 'package:noramusic/features/agent/application/agent_tools.dart';

Track _track(String id, String title, String artist, {String source = 'kw'}) =>
    Track(
      key: SongKey(sourceCode: SourceCode(source), remoteSongId: id),
      title: title,
      artists: [ArtistRef(name: artist)],
      sourceLabel: source,
      createdAt: DateTime.utc(2024),
      updatedAt: DateTime.utc(2024),
    );

void main() {
  test('normalization ignores punctuation and case', () {
    expect(normalizeAgentText('  Hello，World! '), 'helloworld');
    expect(agentArtistMatches(_track('1', 'Song', '周杰伦'), ' 周杰伦 '), isTrue);
  });

  test('natural language source aliases resolve to registered codes', () {
    expect(normalizeAgentSourceCode('网易云音乐'), 'wy');
    expect(normalizeAgentSourceCode('netease'), 'wy');
    expect(normalizeAgentSourceCode('QQ音乐'), 'tx');
    expect(normalizeAgentSourceCode('酷我'), 'kw');
    expect(normalizeAgentSourceCode('汽水音乐'), 'qs');
  });

  test('exact title and requested artist rank first', () {
    final exact = _track('exact', '晴天', '周杰伦');
    final live = _track('live', '晴天 Live', '周杰伦');
    final other = _track('other', '晴天', '其他歌手');
    final ranked = rankAgentTracks(
      [live, other, exact],
      query: '晴天',
      artist: '周杰伦',
    );
    expect(ranked.take(2).map((track) => track.key.remoteSongId), [
      'exact',
      'live',
    ]);
  });

  test('same SongKey is deduplicated by stable key', () {
    final first = _track('same', '晴天', '周杰伦');
    final duplicate = _track('same', '晴天 (Remaster)', '周杰伦');
    final ranked = rankAgentTracks([first, duplicate], query: '晴天');
    expect(ranked, hasLength(1));
    expect(ranked.single.key.remoteSongId, 'same');
  });

  test('agent exposes direct execution tools without a selection gate', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final registry = container.read(agentToolRegistryProvider);
    final names = registry.definitions
        .map((definition) => definition['name'])
        .toSet();
    expect(
      names,
      containsAll([
        'play_song',
        'play_artist',
        'favorite_song',
        'add_current_to_playlist',
        'play_playlist',
        'set_playback_mode',
        'seek_playback',
        'set_volume',
        'set_sleep_timer',
        'show_current_lyrics',
        'read_current_lyrics',
        'play_chart',
        'play_category',
        'favorite_playlist',
        'play_album',
        'discover_playlists',
        'find_song_by_lyrics',
        'find_similar_tracks',
        'list_library',
        'play_library',
        'import_playlist',
      ]),
    );
    expect(names, isNot(contains('follow_artist')));
    expect(names, isNot(contains('unfollow_artist')));
    final favoritePlaylist = registry.definitions.firstWhere(
      (definition) => definition['name'] == 'favorite_playlist',
    );
    final properties =
        (favoritePlaylist['parameters'] as Map<String, dynamic>)['properties']
            as Map<String, dynamic>;
    expect(properties, contains('playlist_ref'));
    expect(properties, contains('result_index'));
    registry.selectReference('missing-reference');
  });
}
