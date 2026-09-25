import 'package:noramusic/domain/models/runtime_bridge.dart';

/// LX 运行时传输抽象。domain 只依赖它，不依赖 Pigeon / 平台通道。
///
/// 实现职责：把 [RuntimeCommand] 编解码成桥 DTO、把回包按代次校验后交回、
/// 用 `Future.timeout` 作为兜底（仅停止 Dart 侧等待，真正回收卡死 JS 由
/// 原生 watchdog 完成）。预算耗尽、进程回收或协议错误一律以
/// [SourceException] 失败，绝不用空结果伪装成功。
///
/// 代次状态机（[ActiveSourceState]）、在途登记（[RuntimeRequestRegistry]）
/// 与激活编排属于上层 controller，不在传输层，便于纯 Dart 单测。
abstract interface class LxRuntimeGateway {
  /// 加载并握手脚本。成功返回脚本 `inited` 声明的 sources（原始 JSON 解码），
  /// 交由 `SourceHandshakeParser` 校验；失败抛 [SourceException]。
  Future<Map<String, Object?>> loadScript(LoadScriptCommand command);

  /// 解析 musicUrl。成功返回校验过 source/action 的信封；失败抛 [SourceException]。
  Future<ResolvedUrlEnvelope> requestMusicUrl(RequestMusicUrlCommand command);

  /// 取消在途请求。晚到结果由上层登记表演算丢弃，这里只下发取消。
  Future<void> cancelRequest(CancelRequestCommand command);

  /// 释放运行时。超时由原生 watchdog 回收进程。
  Future<void> disposeRuntime(DisposeRuntimeCommand command);

  /// 原生主动上报的事件（crash / log）。上层据此递增代次、清能力。
  Stream<RuntimeEvent> get events;
}
