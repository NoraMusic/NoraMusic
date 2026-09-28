import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

const _domains = {
  'kw': ['kuwo.cn'],
  'kg': ['kugou.com'],
  'tx': ['y.qq.com', 'qqmusic.qq.com', 'qm.qq.com'],
  'wy': ['music.163.com', '163cn.tv'],
  'mg': ['migu.cn'],
  'qs': ['qishui.douyin.com', 'music.douyin.com'],
};

Uri? _link(String input) {
  final text = RegExp(
    r'https?://[^\s<>“”"\x27]+',
    caseSensitive: false,
  ).firstMatch(input)?.group(0)?.replaceFirst(RegExp(r'[。，、；！？）)\]】]+$'), '');
  return text == null ? null : Uri.tryParse(text);
}

String? detectPlaylistSource(String input) {
  final uri = _link(input);
  if (uri == null) return null;
  for (final entry in _domains.entries) {
    if (entry.value.any(
      (host) => uri.host == host || uri.host.endsWith('.$host'),
    )) {
      return entry.key;
    }
  }
  return null;
}

void _validateInput(String input, String source) {
  if (!_domains.containsKey(source)) {
    throw const FormatException('当前尚不支持该平台导入');
  }
  if (input.trim().isEmpty || input.length > 2048) {
    throw const FormatException('请输入有效的歌单 ID 或分享链接');
  }
}

void _validateLink(Uri uri, String source) {
  if (!{'http', 'https'}.contains(uri.scheme) ||
      uri.userInfo.isNotEmpty ||
      uri.port != (uri.scheme == 'https' ? 443 : 80) ||
      detectPlaylistSource(uri.toString()) != source) {
    throw const FormatException('链接与所选平台不符，或不是有效的公开歌单链接');
  }
  if (source == 'qs' &&
      (uri.scheme != 'https' ||
          !((uri.host == 'qishui.douyin.com' && uri.path.startsWith('/s/')) ||
              (uri.host == 'music.douyin.com' &&
                  uri.path == '/qishui/share/playlist')))) {
    throw const FormatException('请使用汽水音乐官方歌单分享链接');
  }
  final path = '${uri.path}/${Uri.tryParse(uri.fragment)?.path ?? ''}';
  if (RegExp(
    r'(^|/)(song|songDetail|songdetail|album|artist|singer|video)(/|\.|$)',
  ).hasMatch(path)) {
    throw const FormatException('请提供歌单链接，而不是歌曲、专辑或歌手链接');
  }
}

bool _validId(String id, String source) =>
    RegExp(r'^\d{1,100}$').hasMatch(id) ||
    (source == 'kg' &&
        RegExp(r'^(gcid_[A-Za-z0-9]{1,100}|collection_[A-Za-z0-9_]{1,100})$')
            .hasMatch(id));

CatalogEntityKey _key(String id, String source) => CatalogEntityKey(
  source: SourceCode(source),
  remoteId: id,
  kind: CatalogEntityKind.playlist,
);

CatalogEntityKey parsePlaylistReference(String input, String source) {
  _validateInput(input, source);
  if (source == 'qs') {
    final uri = _link(input);
    if (uri == null) throw const FormatException('请粘贴汽水歌单分享链接');
    _validateLink(uri, source);
    final id = uri.queryParameters['playlist_id'] ?? '';
    if (uri.host != 'music.douyin.com' || !RegExp(r'^\d{1,24}$').hasMatch(id)) {
      throw const FormatException('汽水歌单 ID 缺失，需要解析分享短链');
    }
    return _key(id, source);
  }
  var id = input.trim();
  if (source == 'kg' && id.startsWith('id_')) id = id.substring(3);
  if (_validId(id, source)) return _key(id, source);
  final uri = _link(input);
  if (uri == null) throw const FormatException('未识别到歌单链接或 ID');
  _validateLink(uri, source);
  final fragment = Uri.tryParse(uri.fragment);
  final query = {...uri.queryParameters, ...?fragment?.queryParameters};
  final keys = switch (source) {
    'kg' => ['global_collection_id', 'gcid', 'specialid'],
    'tx' => ['disstid', 'id'],
    'mg' => ['playlistId', 'id'],
    'kw' => ['pid', 'id'],
    _ => ['id'],
  };
  // A short-link's id/chain is not the playlist ID.
  final short =
      uri.host == '163cn.tv' ||
      (source == 'tx' && uri.path.contains('/base/fcgi-bin/')) ||
      (source == 'kg' &&
          query.containsKey('chain') &&
          !query.containsKey('global_collection_id'));
  id = '';
  if (!short) {
    for (final key in keys) {
      if (query[key]?.isNotEmpty == true) {
        id = query[key]!;
        break;
      }
    }
  }
  if (id.isEmpty) {
    id =
        RegExp(
          r'(?:playlist(?:_detail)?|playsquare|songlist|special/single)/(\d+|gcid_[A-Za-z0-9]+|collection_[A-Za-z0-9_]+)(?:/|\.html|-[0-9-]+\.html|$)',
        ).firstMatch(uri.path)?.group(1) ??
        '';
  }
  if (!_validId(id, source)) {
    throw const FormatException('未识别到歌单 ID，请检查分享链接是否有效');
  }
  return _key(id, source);
}

final playlistReferenceResolverProvider = Provider((ref) {
  final clients = <String, CatalogHttpClient>{};
  ref.onDispose(() {
    for (final client in clients.values) {
      client.close();
    }
  });
  return PlaylistReferenceResolver(
    (source) => clients.putIfAbsent(
      source,
      () => CatalogHttpClient(
        scheduler: ref.read(platformRequestSchedulerProvider),
        allowedHosts: PlaylistReferenceResolver.hosts[source]!,
      ),
    ),
  );
});

/// Resolves public share references through the isolated catalog scheduler.
/// LX's songList adapters define redirect and Kugou command semantics.
class PlaylistReferenceResolver {
  PlaylistReferenceResolver(this.clientFor);
  final CatalogHttpClient Function(String source) clientFor;
  static const hosts = {
    'kw': {'www.kuwo.cn', 'm.kuwo.cn', 'kuwo.cn'},
    'kg': {
      'www.kugou.com',
      'm.kugou.com',
      'm3ws.kugou.com',
      't.kugou.com',
      'www2.kugou.kugou.com',
    },
    'tx': {
      'y.qq.com',
      'i.y.qq.com',
      'c.y.qq.com',
      'c6.y.qq.com',
      'qm.qq.com',
      'qqmusic.qq.com',
    },
    'wy': {'music.163.com', 'y.music.163.com', '163cn.tv'},
    'mg': {'music.migu.cn', 'm.music.migu.cn', 'h5.nf.migu.cn'},
    'qs': {'qishui.douyin.com', 'music.douyin.com'},
  };

  Future<CatalogEntityKey> resolve(
    String input,
    String source,
    RequestScope scope,
  ) async {
    _validateInput(input, source);
    final lifetime = RequestLifetime(scope)..check();
    // Preserve numeric special IDs; share codes use an explicit prefix.
    final code = source == 'kg'
        ? RegExp(
            r'^(?:酷狗码|分享码|code)\s*[:：]?\s*(\d{1,100})$',
            caseSensitive: false,
          ).firstMatch(input.trim())?.group(1)
        : null;
    if (code != null) return _resolveCode(code, scope);
    try {
      return parsePlaylistReference(input, source);
    } on FormatException {
      final uri = _link(input);
      if (uri == null) rethrow;
      _validateLink(uri, source);
    }
    var uri = _link(input)!;
    final visited = <Uri>{};
    for (var hop = 0; hop < 5; hop++) {
      lifetime.check();
      _validateLink(uri, source);
      if (!visited.add(uri)) break;
      final response = await clientFor(source).get(
        uri,
        platform: source,
        scope: scope,
        attempts: HttpAttemptBudget(),
        followRedirects: false,
        headers: const {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 13_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1',
        },
      );
      lifetime.check();
      if ({301, 302, 303, 307, 308}.contains(response.status)) {
        uri = uri.resolve(response.headers['location']!);
        _validateLink(uri, source);
        try {
          return parsePlaylistReference(uri.toString(), source);
        } on FormatException {
          continue;
        }
      }
      if (source == 'kg') {
        final match = RegExp(
          r'"global_collection_id"\s*:\s*"(collection_[A-Za-z0-9_]{1,100})"',
        ).firstMatch(response.body ?? '');
        if (match != null) return _key(match.group(1)!, source);
      }
      break;
    }
    throw const FormatException('分享链接未返回有效歌单，请复制完整歌单链接后重试');
  }

  Future<CatalogEntityKey> _resolveCode(String code, RequestScope scope) async {
    final response = await clientFor('kg').read(
      Uri.https('t.kugou.com', '/command/'),
      platform: 'kg',
      scope: scope,
      attempts: HttpAttemptBudget(),
      headers: const {
        'KG-RC': '1',
        'KG-THash': 'network_super_call.cpp:3676261689:379',
        'User-Agent': '',
      },
      // Public protocol constants from LX, not user credentials.
      jsonBody: {
        'appid': 1001,
        'clientver': 9020,
        'mid': '21511157a05844bd085308bc76ef3343',
        'clienttime': 640612895,
        'key': '36164c4015e704673c588ee202b9ecb8',
        'data': code,
      },
    );
    RequestLifetime(scope).check();
    final root = jsonDecode(response.body ?? '{}');
    if (root is Map &&
        '${root['status']}' == '1' &&
        '${root['error_code'] ?? root['errcode'] ?? root['err_code']}' == '0') {
      final data = root['data'] ?? root['info'];
      final info = data is Map ? data['info'] : null;
      if (info is Map && {'2', '4'}.contains('${info['type']}')) {
        final collection = '${info['global_collection_id'] ?? ''}';
        if (RegExp(r'^collection_[A-Za-z0-9_]{1,100}$').hasMatch(collection)) {
          return _key(collection, 'kg');
        }
        final id = '${info['id'] ?? ''}';
        if ('${info['type']}' == '2' &&
            collection.isEmpty &&
            RegExp(r'^\d{1,100}$').hasMatch(id)) {
          return _key(id, 'kg');
        }
      }
    }
    throw const FormatException('酷狗分享码无效、已过期或不是歌单，请重新复制');
  }
}
