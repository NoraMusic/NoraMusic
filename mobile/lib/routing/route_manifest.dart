/// Acceptance contract between the prototype screen registry and production
/// routes. Keep stable IDs here; widgets remain owned by their feature modules.
final class PrototypeRouteMapping {
  const PrototypeRouteMapping({
    required this.prototypeId,
    required this.path,
    required this.location,
    required this.routeKey,
  });

  final String prototypeId;
  final String path;
  final String location;
  final String routeKey;
}

final class RouteAcceptanceCase {
  const RouteAcceptanceCase({required this.location, required this.routeKey});

  final String location;
  final String routeKey;
}

abstract final class RouteManifest {
  static const prototypeMappings = <PrototypeRouteMapping>[
    PrototypeRouteMapping(
      prototypeId: 'discover',
      path: '/discover',
      location: '/discover',
      routeKey: 'discover',
    ),
    PrototypeRouteMapping(
      prototypeId: 'library',
      path: '/library',
      location: '/library',
      routeKey: 'library',
    ),
    PrototypeRouteMapping(
      prototypeId: 'together',
      path: '/together',
      location: '/together',
      routeKey: 'together',
    ),
    PrototypeRouteMapping(
      prototypeId: 'profile',
      path: '/profile',
      location: '/profile',
      routeKey: 'profile',
    ),
    PrototypeRouteMapping(
      prototypeId: 'player',
      path: '/player',
      location: '/player',
      routeKey: 'player',
    ),
    PrototypeRouteMapping(
      prototypeId: 'drive-mode',
      path: '/drive-mode',
      location: '/drive-mode',
      routeKey: 'driveMode',
    ),
    PrototypeRouteMapping(
      prototypeId: 'song-info',
      path: '/song/:trackKey/info',
      location: '/song/kw%3Atrack-001/info',
      routeKey: 'songInfo',
    ),
    PrototypeRouteMapping(
      prototypeId: 'audio-effects',
      path: '/settings/effects',
      location: '/settings/effects',
      routeKey: 'effects',
    ),
    PrototypeRouteMapping(
      prototypeId: 'audio-output-compare',
      path: '/settings/output',
      location: '/settings/output',
      routeKey: 'output',
    ),
    PrototypeRouteMapping(
      prototypeId: 'search',
      path: '/search',
      location: '/search?q=anything&source=kw',
      routeKey: 'search',
    ),
    PrototypeRouteMapping(
      prototypeId: 'pl-detail',
      path: '/playlist/:playlistId',
      location: '/playlist/kw%3Apl-90s',
      routeKey: 'playlist',
    ),
    PrototypeRouteMapping(
      prototypeId: 'artist',
      path: '/artist/:artistId',
      location: '/artist/kw%3Aartist-jay',
      routeKey: 'artist',
    ),
    PrototypeRouteMapping(
      prototypeId: 'album',
      path: '/album/:albumId',
      location: '/album/kw%3Aalbum-yehuimei',
      routeKey: 'album',
    ),
    PrototypeRouteMapping(
      prototypeId: 'favorites',
      path: '/library/favorites',
      location: '/library/favorites',
      routeKey: 'favorites',
    ),
    PrototypeRouteMapping(
      prototypeId: 'pl-user',
      path: '/library/playlists',
      location: '/library/playlists',
      routeKey: 'userPlaylists',
    ),
    PrototypeRouteMapping(
      prototypeId: 'pl-refresh',
      path: '/library/playlists/refresh',
      location: '/library/playlists/refresh',
      routeKey: 'playlistRefresh',
    ),
    PrototypeRouteMapping(
      prototypeId: 'pl-import',
      path: '/library/playlists/import',
      location: '/library/playlists/import',
      routeKey: 'playlistImport',
    ),
    PrototypeRouteMapping(
      prototypeId: 'local-music',
      path: '/library/local',
      location: '/library/local',
      routeKey: 'localMusic',
    ),
    PrototypeRouteMapping(
      prototypeId: 'recent',
      path: '/library/recent',
      location: '/library/recent',
      routeKey: 'recent',
    ),
    PrototypeRouteMapping(
      prototypeId: 'downloads',
      path: '/library/downloads',
      location: '/library/downloads',
      routeKey: 'downloads',
    ),
    PrototypeRouteMapping(
      prototypeId: 'lt-create',
      path: '/together/create',
      location: '/together/create',
      routeKey: 'roomCreate',
    ),
    PrototypeRouteMapping(
      prototypeId: 'lt-join',
      path: '/together/join',
      location: '/together/join',
      routeKey: 'roomJoin',
    ),
    PrototypeRouteMapping(
      prototypeId: 'lt-room',
      path: '/together/room/:roomId',
      location: '/together/room/room-42',
      routeKey: 'room',
    ),
    PrototypeRouteMapping(
      prototypeId: 'lt-settings',
      path: '/together/room/:roomId/settings',
      location: '/together/room/room-42/settings',
      routeKey: 'roomSettings',
    ),
    PrototypeRouteMapping(
      prototypeId: 'lt-recent',
      path: '/together/recent',
      location: '/together/recent',
      routeKey: 'recentRooms',
    ),
    PrototypeRouteMapping(
      prototypeId: 'account',
      path: '/account',
      location: '/account',
      routeKey: 'account',
    ),
    PrototypeRouteMapping(
      prototypeId: 'account-profile',
      path: '/account/profile',
      location: '/account/profile',
      routeKey: 'accountProfile',
    ),
    PrototypeRouteMapping(
      prototypeId: 'cloud-server',
      path: '/account/server',
      location: '/account/server',
      routeKey: 'accountServer',
    ),
    PrototypeRouteMapping(
      prototypeId: 'cloud-sync',
      path: '/account/sync',
      location: '/account/sync',
      routeKey: 'accountSync',
    ),
    PrototypeRouteMapping(
      prototypeId: 'settings',
      path: '/settings',
      location: '/settings',
      routeKey: 'settings',
    ),
    PrototypeRouteMapping(
      prototypeId: 'settings-search',
      path: '/settings/search',
      location: '/settings/search?q=audio',
      routeKey: 'settingsSearch',
    ),
    PrototypeRouteMapping(
      prototypeId: 'nav-settings',
      path: '/settings/navigation',
      location: '/settings/navigation',
      routeKey: 'navigationSettings',
    ),
    PrototypeRouteMapping(
      prototypeId: 'sources',
      path: '/settings/sources',
      location: '/settings/sources',
      routeKey: 'sources',
    ),
    PrototypeRouteMapping(
      prototypeId: 'lx-sync',
      path: '/settings/lx-sync',
      location: '/settings/lx-sync',
      routeKey: 'lxSync',
    ),
    PrototypeRouteMapping(
      prototypeId: 'dir-monitor',
      path: '/settings/directories',
      location: '/settings/directories',
      routeKey: 'directories',
    ),
    PrototypeRouteMapping(
      prototypeId: 'storage',
      path: '/settings/storage',
      location: '/settings/storage',
      routeKey: 'storage',
    ),
    PrototypeRouteMapping(
      prototypeId: 'maintenance',
      path: '/settings/maintenance',
      location: '/settings/maintenance',
      routeKey: 'maintenance',
    ),
    PrototypeRouteMapping(
      prototypeId: 'system-access',
      path: '/settings/permissions',
      location: '/settings/permissions',
      routeKey: 'permissions',
    ),
    PrototypeRouteMapping(
      prototypeId: 'update',
      path: '/settings/update',
      location: '/settings/update',
      routeKey: 'update',
    ),
    PrototypeRouteMapping(
      prototypeId: 'floating-lyrics',
      path: '/settings/floating-lyrics',
      location: '/settings/floating-lyrics',
      routeKey: 'floatingLyrics',
    ),
    PrototypeRouteMapping(
      prototypeId: 'bt-lyrics',
      path: '/settings/bluetooth-lyrics',
      location: '/settings/bluetooth-lyrics',
      routeKey: 'bluetoothLyrics',
    ),
    PrototypeRouteMapping(
      prototypeId: 'cast',
      path: '/cast',
      location: '/cast',
      routeKey: 'cast',
    ),
    PrototypeRouteMapping(
      prototypeId: 'recognition',
      path: '/recognition',
      location: '/recognition',
      routeKey: 'recognition',
    ),
    PrototypeRouteMapping(
      prototypeId: 'share-create',
      path: '/share/create',
      location: '/share/create',
      routeKey: 'shareCreate',
    ),
    PrototypeRouteMapping(
      prototypeId: 'share-poster',
      path: '/share/:shareId',
      location: '/share/share-42',
      routeKey: 'share',
    ),
    PrototypeRouteMapping(
      prototypeId: 'assistant',
      path: '/assistant',
      location: '/assistant',
      routeKey: 'assistant',
    ),
    PrototypeRouteMapping(
      prototypeId: 'assistant-settings',
      path: '/assistant/settings',
      location: '/assistant/settings',
      routeKey: 'assistantSettings',
    ),
    PrototypeRouteMapping(
      prototypeId: 'assistant-tools',
      path: '/assistant/tools',
      location: '/assistant/tools',
      routeKey: 'assistantTools',
    ),
  ];

  static final reachableRoutes = List<RouteAcceptanceCase>.unmodifiable([
    for (final mapping in prototypeMappings)
      RouteAcceptanceCase(
        location: mapping.location,
        routeKey: mapping.routeKey,
      ),
    RouteAcceptanceCase(location: '/player/queue', routeKey: 'playerQueue'),
    RouteAcceptanceCase(location: '/player/lyrics', routeKey: 'playerLyrics'),
  ]);
}
