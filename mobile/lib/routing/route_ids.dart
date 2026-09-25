/// URL-safe locations and validation for identities carried by routes.
///
/// The catalog prefix is a platform code, never an LX script or cloud server ID.
abstract final class RouteIds {
  static final RegExp _sourceCode = RegExp(r'^[a-z0-9_-]{1,32}$');
  static final RegExp _serverId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool validSourceCode(String? value) =>
      value == null || _sourceCode.hasMatch(value);

  static bool validCatalogId(String? value) {
    if (value == null) return false;
    final separator = value.indexOf(':');
    if (separator < 1) return false;
    final source = value.substring(0, separator);
    final encodedRemoteId = value.substring(separator + 1);
    if (!_sourceCode.hasMatch(source) || encodedRemoteId.isEmpty) return false;
    try {
      return _validRemoteId(Uri.decodeComponent(encodedRemoteId));
    } on ArgumentError {
      return false;
    }
  }

  static bool validPlaylistId(String? value) =>
      value != null && (_uuid.hasMatch(value) || validCatalogId(value));

  static bool validServerId(String? value) =>
      value != null && _serverId.hasMatch(value);

  static bool _validRemoteId(String value) {
    if (value.trim().isEmpty || value.length > 512) return false;
    return !value.runes.any((rune) => rune < 0x20 || rune == 0x7f);
  }

  static String catalogPathSegment(String sourceCode, String remoteId) {
    if (!_sourceCode.hasMatch(sourceCode) || !_validRemoteId(remoteId)) {
      throw ArgumentError('Invalid catalog identity');
    }
    return Uri.encodeComponent('$sourceCode:${Uri.encodeComponent(remoteId)}');
  }

  static String artist(String sourceCode, String remoteId) =>
      '/artist/${catalogPathSegment(sourceCode, remoteId)}';

  static String album(String sourceCode, String remoteId) =>
      '/album/${catalogPathSegment(sourceCode, remoteId)}';

  static String trackInfo(String sourceCode, String remoteId) =>
      '/song/${catalogPathSegment(sourceCode, remoteId)}/info';

  static String playlist(String playlistId) {
    if (!validPlaylistId(playlistId)) {
      throw ArgumentError.value(playlistId, 'playlistId');
    }
    return '/playlist/${Uri.encodeComponent(playlistId)}';
  }

  static String room(String roomId) {
    if (!validServerId(roomId)) throw ArgumentError.value(roomId, 'roomId');
    return '/together/room/${Uri.encodeComponent(roomId)}';
  }

  static String share(String shareId) {
    if (!validServerId(shareId)) {
      throw ArgumentError.value(shareId, 'shareId');
    }
    return '/share/${Uri.encodeComponent(shareId)}';
  }

  static String search(String query, {String? sourceCode}) {
    if (!validSourceCode(sourceCode)) {
      throw ArgumentError.value(sourceCode, 'sourceCode');
    }
    final parameters = <String, String>{'q': query};
    if (sourceCode != null) parameters['source'] = sourceCode;
    return Uri(path: '/search', queryParameters: parameters).toString();
  }
}
