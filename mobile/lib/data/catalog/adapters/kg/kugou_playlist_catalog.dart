import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

final class KugouPlaylistCatalog {
  KugouPlaylistCatalog(this.transport, this.mapTrack);

  final CatalogTransport transport;
  final Track Function(Map<String, dynamic>) mapTrack;
  static const _clientTime = '1586163263991';
  static const headers = {
    'Referer': 'https://m3ws.kugou.com/share/index.php',
    'User-Agent':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 11_0 like Mac OS X) '
        'AppleWebKit/604.1.38 Version/11.0 Mobile/15A372 Safari/604.1',
    'mid': _clientTime,
    'clienttime': _clientTime,
    'dfid': '-',
  };

  // Public legacy protocol signing constants, not account credentials.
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

  Map<String, dynamic> _data(Object? value) {
    final root = object(value);
    if (text(root['status']) != '1' ||
        text(root['errcode'] ?? root['err_code']) != '0') {
      throw catalogFailure(ErrorCodes.catalogUnavailable, '酷狗歌单请求失败，请重试');
    }
    return object(root['data']);
  }

  String _collectionId(Object? value) {
    final id = requiredText(value);
    if (!RegExp(r'^collection_[A-Za-z0-9_]{1,100}$').hasMatch(id)) schema();
    return id;
  }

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
