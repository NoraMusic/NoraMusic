import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

/// 酷狗（kg）歌单域子目录：按数字 specialid / collection_xxx / gcid_xxx
/// 三种 id 形态取歌单详情与曲目，供 KugouCatalogAdapter 委托。
final class KugouPlaylistCatalog {
  /// 绑定歌单专用传输与曲目映射回调（由主适配器注入以保持映射一致）。
  KugouPlaylistCatalog(this.transport, this.mapTrack);

  /// 歌单域传输通道，需携带酷狗歌单请求头。
  final CatalogTransport transport;
  /// 主适配器的 mapTrack（playlist=true 分支）。
  final Track Function(Map<String, dynamic>) mapTrack;
  /// 公开遗留协议使用的固定客户端时间戳常量。
  static const _clientTime = '1586163263991';
  /// 歌单接口要求的请求头：模拟移动端分享页来源。
  static const headers = {
    'Referer': 'https://m3ws.kugou.com/share/index.php',
    'User-Agent':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 11_0 like Mac OS X) '
        'AppleWebKit/604.1.38 Version/11.0 Mobile/15A372 Safari/604.1',
    'mid': _clientTime,
    'clienttime': _clientTime,
    'dfid': '-',
  };

  // 公开遗留协议的签名常量，不是账号凭据。
  /// 生成带签名的请求 URL：GET 与 POST 使用不同的公开 salt，
  /// 参数按 key 排序拼接（POST 再附加 JSON body）前后包 salt 做 MD5。
  Uri _signedUri(
    String host,
    String path,
    Map<String, String> parameters, {
    Map<String, Object?>? body,
  }) {
    final salt = body == null
        ? 'NVPh5oo715z5DIWAeQlhMDsWXXQV4hwt'
        : 'OIlwieks28dk2k092lksi2UIkp';
    final fields = parameters.entries.map((e) => '${e.key}=${e.value}').toList()
      ..sort();
    final signature = md5
        .convert(
          utf8.encode(
            '$salt${fields.join()}${body == null ? '' : jsonEncode(body)}$salt',
          ),
        )
        .toString();
    return Uri.https(host, path, {...parameters, 'signature': signature});
  }

  /// 统一解包：status=1 且错误码为 0 才算成功，否则按目录不可用抛出重试提示。
  Map<String, dynamic> _data(Object? value) {
    final root = object(value);
    if (text(root['status']) != '1' ||
        text(root['errcode'] ?? root['err_code']) != '0') {
      throw catalogFailure(ErrorCodes.catalogUnavailable, '酷狗歌单请求失败，请重试');
    }
    return object(root['data']);
  }

  /// 校验集合 id 必须是 `collection_` 前缀的合法形态。
  String _collectionId(Object? value) {
    final id = requiredText(value);
    if (!RegExp(r'^collection_[A-Za-z0-9_]{1,100}$').hasMatch(id)) schema();
    return id;
  }

  /// 歌单接口的公共匿名客户端参数集（appid/版本号/固定时间戳等）。
  Map<String, String> _parameters(String id) => {
    'appid': '1058',
    'specialid': '0',
    'global_specialid': id,
    'srcappid': '2919',
    'clientver': '20000',
    'clienttime': _clientTime,
    'mid': _clientTime,
    'uuid': _clientTime,
    'dfid': '-',
  };

  /// 按 id 形态路由取歌单信息：纯数字走 v5 旧接口；`gcid_` 先 batch_decode
  /// 换成 collection id；`collection_` 走签名版 info_v2，并把解析出的
  /// global_specialid 回填进 data 供曲目页使用。
  Future<CatalogDocument> _info(String id, RequestScope scope) async {
    if (RegExp(r'^\d{1,100}$').hasMatch(id)) {
      return transport.get(
        Uri.http('mobilecdnbj.kugou.com', '/api/v5/special/info', {
          'specialid': id,
        }),
        scope: scope,
        resource: 'playlistInfo',
        validate: (value) {
          final data = _data(value);
          if (text(data['specialid']) != id) schema();
          _collectionId(data['global_specialid']);
          count(data['songcount']);
          requiredText(data['specialname']);
        },
      );
    }
    var collectionId = id;
    if (RegExp(r'^gcid_[A-Za-z0-9]{1,100}$').hasMatch(id)) {
      final body = <String, Object?>{
        'ret_info': 1,
        'data': [
          {'id': id, 'id_type': 2},
        ],
      };
      // 单个 gcid 解码结果必须恰好一行，否则视为 id 失效。
      String parse(Object? value) {
        final rows = array(_data(value)['list']);
        if (rows.length != 1) schema();
        return _collectionId(object(rows.single)['global_collection_id']);
      }

      final decoded = await transport.get(
        _signedUri('t.kugou.com', '/v1/songlist/batch_decode', {
          'dfid': '-',
          'appid': '1005',
          'mid': '0',
          'clientver': '20109',
          'clienttime': '640612895',
          'uuid': '-',
        }, body: body),
        scope: scope,
        resource: 'playlistId',
        jsonBody: body,
        validate: parse,
      );
      collectionId = parse(decoded.value);
    }
    collectionId = _collectionId(collectionId);
    return transport
        .get(
          _signedUri('mobiles.kugou.com', '/api/v5/special/info_v2', {
            ..._parameters(collectionId),
            'format': 'json',
          }),
          scope: scope,
          resource: 'playlistInfo',
          validate: (value) {
            final data = _data(value);
            count(data['songcount']);
            requiredText(data['specialname']);
            if (text(data['global_specialid']).isNotEmpty &&
                text(data['global_specialid']) != collectionId) {
              schema();
            }
          },
        )
        .then(
          (document) => CatalogDocument(
            {
              ...object(document.value),
              'data': {
                ..._data(document.value),
                'global_specialid': collectionId,
              },
            },
            document.fetchedAt,
            document.stale,
          ),
        );
  }

  /// 歌单详情 → Playlist，标题/封面/简介取自 info 响应。
  Future<Playlist> playlist(String id, RequestScope scope) async {
    final data = _data((await _info(id, scope)).value);
    return makePlaylist(
      SourceCode('kg'),
      id: id,
      title: data['specialname'],
      cover: data['imgurl'],
      description: data['intro'],
    );
  }

  /// 歌单曲目页：先取 info 得 collection id 与总数兜底，再请求 song_v2；
  /// 本页行数与按总数推算的期望值不符即判定翻页停滞（酷狗会静默返回短页）。
  Future<CatalogPage<Track>> tracks(
    String id,
    PageRequest page,
    RequestScope scope,
  ) async {
    final info = await _info(id, scope);
    final metadata = _data(info.value);
    final collectionId = _collectionId(metadata['global_specialid']);
    final response = await transport.get(
      _signedUri('mobiles.kugou.com', '/api/v5/special/song_v2', {
        ..._parameters(collectionId),
        'plat': '0',
        'version': '8000',
        'page': '${page.page}',
        'pagesize': '${page.pageSize}',
      }),
      scope: scope,
      resource: 'playlistTracks',
      validate: (value) {
        final data = _data(value);
        final total = count(data['total'] ?? metadata['songcount']);
        final rows = array(data['info']);
        final expected = (total - (page.page - 1) * page.pageSize).clamp(
          0,
          page.pageSize,
        );
        if (rows.length != expected) {
          throw catalogFailure(
            ErrorCodes.paginationStalled,
            '酷狗歌单返回不完整，请重试当前页',
          );
        }
        mapItems(rows, mapTrack, (track) => track.key);
      },
    );
    final data = _data(response.value);
    final rows = array(data['info']);
    final mapped = mapItems(rows, mapTrack, (track) => track.key);
    final total = count(data['total'] ?? metadata['songcount']);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: total,
        hasMore: page.page * page.pageSize < total,
        providerRawCount: rows.length,
        providerPageFingerprint: pageFingerprint(rows),
      ),
      fetchedAt: info.fetchedAt.isBefore(response.fetchedAt)
          ? info.fetchedAt
          : response.fetchedAt,
      stale: info.stale || response.stale,
      warnings: mapped.warnings,
    );
  }
}
