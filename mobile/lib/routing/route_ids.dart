/// 提供 URL 安全的路由地址构造，以及路由所携带身份信息的合法性校验。
///
/// 目录 ID 的前缀是音源平台编码，绝不是 LX 脚本或云服务器 ID。
abstract final class RouteIds {
  static const _unavailableOnIOS = [
    '/settings/permissions',
    '/settings/directories',
    '/settings/notifications',
    '/settings/floating-lyrics',
    '/settings/update',
    '/settings/sources',
    '/player/output',
  ];

  /// iOS 路由和设置搜索共用尚未适配的页面清单。
  static bool supportsIOS(String path) => !_unavailableOnIOS.any(
    (prefix) => path == prefix || path.startsWith('$prefix/'),
  );

  static final RegExp _sourceCode = RegExp(r'^[a-z0-9_-]{1,32}$');
  static final RegExp _serverId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// 音源编码是否合法（小写字母数字与 -_，最长 32 位）；null 视为未指定、放行。
  static bool validSourceCode(String? value) =>
      value == null || _sourceCode.hasMatch(value);

  /// 目录 ID 是否形如「音源编码:远端 ID」，且远端 ID 经 URL 解码后合法。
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

  /// 歌单 ID：本地 UUID 或云端目录 ID 均可。
  static bool validPlaylistId(String? value) =>
      value != null && (_uuid.hasMatch(value) || validCatalogId(value));

  /// 云服务器侧 ID（如一起听房间）：仅允许字母数字与 -_，最长 128 位。
  static bool validServerId(String? value) =>
      value != null && _serverId.hasMatch(value);

  /// 远端 ID 不能为空白、不超过 512 字符，且不含控制字符。
  static bool _validRemoteId(String value) {
    if (value.trim().isEmpty || value.length > 512) return false;
    return !value.runes.any((rune) => rune < 0x20 || rune == 0x7f);
  }

  /// 把音源编码与远端 ID 组合成双重 URL 编码后的单个路径段；身份非法时抛错。
  static String catalogPathSegment(String sourceCode, String remoteId) {
    if (!_sourceCode.hasMatch(sourceCode) || !_validRemoteId(remoteId)) {
      throw ArgumentError('Invalid catalog identity');
    }
    return Uri.encodeComponent('$sourceCode:${Uri.encodeComponent(remoteId)}');
  }

  /// 歌手详情页地址。
  static String artist(String sourceCode, String remoteId) =>
      '/artist/${catalogPathSegment(sourceCode, remoteId)}';

  /// 专辑详情页地址。
  static String album(String sourceCode, String remoteId) =>
      '/album/${catalogPathSegment(sourceCode, remoteId)}';

  /// 歌曲信息页地址。
  static String trackInfo(String sourceCode, String remoteId) =>
      '/song/${catalogPathSegment(sourceCode, remoteId)}/info';

  /// 歌单详情页地址，要求 ID 合法。
  static String playlist(String playlistId) {
    if (!validPlaylistId(playlistId)) {
      throw ArgumentError.value(playlistId, 'playlistId');
    }
    return '/playlist/${Uri.encodeComponent(playlistId)}';
  }

  /// 一起听房间页地址，要求服务器侧房间 ID 合法。
  static String room(String roomId) {
    if (!validServerId(roomId)) throw ArgumentError.value(roomId, 'roomId');
    return '/together/room/${Uri.encodeComponent(roomId)}';
  }

  /// 搜索页地址，可附带限定音源的查询参数。
  static String search(String query, {String? sourceCode}) {
    if (!validSourceCode(sourceCode)) {
      throw ArgumentError.value(sourceCode, 'sourceCode');
    }
    final parameters = <String, String>{'q': query};
    if (sourceCode != null) parameters['source'] = sourceCode;
    return Uri(path: '/search', queryParameters: parameters).toString();
  }
}
