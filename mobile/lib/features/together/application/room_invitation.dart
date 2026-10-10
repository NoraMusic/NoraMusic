import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';

/// 房间邀请：封装邀请深链（noramusic://invite）的生成与严格解析。
class RoomInvitation {
  /// 构造邀请；server 与 accessCode 可为空（仅房间 ID 形式）。
  const RoomInvitation({required this.roomId, this.server, this.accessCode});
  final String roomId;
  final Uri? server;
  final String? accessCode;
  /// 房间 ID 格式（room_ + 16-64 位字母数字）与访问口令格式校验规则。
  static final _id = RegExp(r'^room_[A-Za-z0-9]{16,64}$');
  static final _code = RegExp(r'^[A-Za-z0-9_-]{6,64}$');

  /// 邀请深链：只携带 room/server/code 白名单参数，服务器地址与口令按需附带。
  String get link => Uri(
    scheme: 'noramusic',
    host: 'invite',
    queryParameters: {
      'room': roomId,
      if (server != null) 'server': server.toString(),
      'code': ?accessCode,
    },
  ).toString();

  /// 生成可直接分享/粘贴的邀请文案（含房间名与深链）。
  String text(String roomName) =>
      '邀请你加入 NoraMusic 一起听\n'
      '$roomName\n$link';

  /// 解析用户粘贴内容：接受纯房间 ID，或恰好包含一条邀请深链的文本。
  /// 对 URI 做白名单校验（禁止 path/fragment/端口/未知参数、参数不得重复），
  /// 并核对房间 ID 与口令格式，防止恶意链接或多余参数被带入加入流程。
  static RoomInvitation parse(String input) {
    final text = input.trim();
    if (_id.hasMatch(text)) return RoomInvitation(roomId: text);
    if (text.length > 8192) {
      throw const ServiceFailure('INVALID_ROOM_INVITATION');
    }
    final links = RegExp(r'noramusic://invite\?[^\s]+')
        .allMatches(text)
        .toList();
    if (links.length != 1) {
      throw const ServiceFailure('INVALID_ROOM_INVITATION');
    }
    try {
      final uri = Uri.parse(links.single.group(0)!);
      if (uri.host != 'invite' ||
          uri.path.isNotEmpty ||
          uri.hasFragment ||
          uri.userInfo.isNotEmpty ||
          uri.hasPort ||
          uri.queryParametersAll.values.any((values) => values.length != 1) ||
          uri.queryParameters.keys.any(
            (key) => !{'room', 'server', 'code'}.contains(key),
          )) {
        throw const FormatException();
      }
      final id = uri.queryParameters['room'] ?? '';
      final code = uri.queryParameters['code'];
      if (!_id.hasMatch(id) || (code != null && !_code.hasMatch(code))) {
        throw const FormatException();
      }
      final server = serviceBase(
        uri.queryParameters['server'] ?? '',
        allowHttp: true,
      );
      return RoomInvitation(roomId: id, server: server, accessCode: code);
    } catch (_) {
      throw const ServiceFailure('INVALID_ROOM_INVITATION');
    }
  }
}

/// 生成 8 位房间访问口令：使用安全随机数，字母表剔除易混淆字符（0/O、1/I/l）。
String generateRoomAccessCode() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  final random = Random.secure();
  return List.generate(
    8,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
}

/// 邀请服务 Provider：注入当前云服务器地址的读取回调。
final roomInvitationServiceProvider = Provider(
  (ref) => RoomInvitationService(
    currentServer: () => ref.read(cloudSessionProvider).baseUrl,
  ),
);

/// 房间邀请的创建/解码服务，绑定当前云服务器配置。
class RoomInvitationService {
  /// 需要传入读取当前云服务器地址的回调（未登录云账号时返回 null）。
  RoomInvitationService({required this.currentServer});
  final String? Function() currentServer;

  /// 解码邀请并校验来源服务器：与当前配置的云服务器不一致时拒绝，
  /// 避免误加入其他服务器上的同名房间。
  RoomInvitation decode(String text) {
    final invitation = RoomInvitation.parse(text);
    if (invitation.server != null) {
      final configured = currentServer();
      if (configured == null ||
          serviceBase(configured, allowHttp: true) != invitation.server) {
        throw const ServiceFailure('ROOM_INVITATION_SERVER_MISMATCH');
      }
    }
    return invitation;
  }

  /// 为房间创建附带当前服务器地址的邀请；未配置云服务时报错。
  RoomInvitation create(String roomId, {String? accessCode}) {
    final server = currentServer();
    if (server == null) throw const ServiceFailure('CLOUD_NOT_CONFIGURED');
    return RoomInvitation(
      roomId: roomId,
      server: serviceBase(server, allowHttp: true),
      accessCode: accessCode,
    );
  }

  /// 从剪贴板读取粘贴文本（走可取消的服务调用封装）。
  Future<String> paste(ServiceCall call) async {
    final data = await call.wait(Clipboard.getData(Clipboard.kTextPlain));
    return data?.text ?? '';
  }

  /// 把邀请文案复制到剪贴板。
  Future<void> copy(String text, ServiceCall call) =>
      call.wait(Clipboard.setData(ClipboardData(text: text)));

  /// 通过系统分享面板分享邀请文案。
  Future<void> share(String text, ServiceCall call) =>
      const SystemRepository().shareText(text, call);
}

/// 把邀请相关的失败码翻译为用户可读提示，其余错误走通用文案。
String invitationError(Object error) => switch (error) {
  ServiceFailure(code: 'INVALID_ROOM_INVITATION') => '未识别到有效邀请，请粘贴完整邀请内容或房间 ID',
  ServiceFailure(code: 'ROOM_INVITATION_SERVER_MISMATCH') =>
    '邀请来自其他云服务器，请在云账号与服务器中确认并切换后再加入',
  _ => failureText(error),
};
