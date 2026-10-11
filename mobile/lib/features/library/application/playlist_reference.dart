import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

// 各平台代码对应的歌单分享域名，用于从链接反推来源。
const _domains = {
  'kw': ['kuwo.cn'],
  'kg': ['kugou.com'],
  'tx': ['y.qq.com', 'qqmusic.qq.com', 'qm.qq.com'],
  'wy': ['music.163.com', '163cn.tv'],
  'mg': ['migu.cn'],
  'qs': ['qishui.douyin.com', 'music.douyin.com'],
};

/// 从任意文本中提取第一个 http(s) 链接，去掉尾部中文标点后解析为 Uri。
Uri? _link(String input) {
  final text = RegExp(
    r'https?://[^\s<>“”"\x27]+',
    caseSensitive: false,
  ).firstMatch(input)?.group(0)?.replaceFirst(RegExp(r'[。，、；！？）)\]】]+$'), '');
  return text == null ? null : Uri.tryParse(text);
}

/// 根据链接域名识别歌单来源平台代码；非已知域名返回 null。
///
/// 允许子域名匹配（如 y.music.163.com），避免用户复制变体链接时识别失败。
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

/// 校验原始输入：平台受支持、内容非空且不超长，避免把整段剪贴板当链接。
void _validateInput(String input, String source) {
  if (!_domains.containsKey(source)) {
    throw const FormatException('当前尚不支持该平台导入');
  }
  if (input.trim().isEmpty || input.length > 2048) {
    throw const FormatException('请输入有效的歌单 ID 或分享链接');
  }
}

/// 校验链接安全性与平台归属：仅公开 http(s)、无内嵌凭据、默认端口，
/// 且域名与所选平台一致；汽水必须是官方分享路径，歌曲/专辑/歌手页一律拒绝。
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

/// 判断解析出的歌单 ID 是否合法：各平台为纯数字，酷狗另支持 gcid_/collection_ 前缀。
bool _validId(String id, String source) =>
    RegExp(r'^\d{1,100}$').hasMatch(id) ||
    (source == 'kg' &&
        RegExp(r'^(gcid_[A-Za-z0-9]{1,100}|collection_[A-Za-z0-9_]{1,100})$')
            .hasMatch(id));

/// 用歌单 ID 与平台代码构造目录歌单实体键。
CatalogEntityKey _key(String id, String source) => CatalogEntityKey(
  source: SourceCode(source),
  remoteId: id,
  kind: CatalogEntityKind.playlist,
);

/// 纯本地解析歌单引用：接受裸 ID 或分享链接，返回平台歌单实体键。
///
/// 汽水短链无法本地解析出 ID，需交给网络解析器；各平台从查询参数、
/// URL 片段和路径中按优先级提取歌单 ID，短链自身的 id/chain 参数要排除。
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
  // 短链里的 id/chain 参数只是跳转追踪值，不是歌单 ID，必须跳过。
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

/// 歌单引用解析器的全局 provider，按平台懒创建并缓存隔离的 HTTP 客户端。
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

/// 通过隔离的目录调度器解析公开分享引用（短链重定向、酷狗分享码）。
/// 重定向与酷狗命令协议语义参照 LX 的 songList 适配器实现。
class PlaylistReferenceResolver {
  /// [clientFor] 按平台代码提供仅限白名单域名的 HTTP 客户端。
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

  /// 解析歌单引用：先尝试本地解析，失败后手动跟随短链重定向（最多 5 跳）提取歌单 ID。
  ///
  /// 每跳都重新校验链接归属并记录已访问 URI，防止重定向环；
  /// 酷狗部分短链不跳转而是内嵌 global_collection_id，需要从响应体兜底提取。
  Future<CatalogEntityKey> resolve(
    String input,
    String source,
    RequestScope scope,
  ) async {
    _validateInput(input, source);
    final lifetime = RequestLifetime(scope)..check();
    // 纯数字的特殊 ID 原样保留；带前缀的酷狗分享码走命令接口解析。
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

  /// 通过酷狗 command 接口把分享码换算为歌单实体键。
  ///
  /// 只接受歌单类型（type 2/4）；优先使用 collection_ 前缀的全局 ID，
  /// 纯数字 ID 仅在无全局 ID 的类型 2 下有效，其余情况一律视为无效或过期。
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
      // 以下为 LX 公开协议常量，并非用户凭据。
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
