import 'package:noramusic/domain/models/song_key.dart';

/// 请求所属通道。
///
/// 宿主解析请求与脚本内子 HTTP 请求必须分表登记，否则 HTTP 回调可能
/// 误完成一个播放请求。
enum RuntimeRequestChannel { host, http }

/// 一次在途请求的身份凭证。结算时必须四项全部匹配。
final class RuntimeRequestToken {
  /// 创建请求身份凭证，绑定通道、脚本与运行时代次。
  const RuntimeRequestToken({
    required this.requestId,
    required this.channel,
    required this.scriptId,
    required this.scriptSha256,
    required this.runtimeGeneration,
  });

  final String requestId;
  final RuntimeRequestChannel channel;
  final SourceScriptId scriptId;
  final String scriptSha256;
  final int runtimeGeneration;
}

/// 一次回包结算的判定结论。
enum RuntimeSettlementOutcome {
  /// 四项匹配且仍在对应通道 pending，可以结算。
  accepted,

  /// 在另一张表里找到：HTTP 回调试图完成播放请求，或反之。
  wrongChannel,

  /// 两张表都没有：已结算、已取消或从未发出。晚到结果无效。
  unknownRequest,

  /// 请求仍在，但代次不同：切源或进程回收后的旧结果。
  staleGeneration,

  /// 请求仍在，但 scriptId 或 hash 不同：不是同一个脚本的结果。
  mismatchedScript,
}

/// 结算判定结果：结论 + 命中的原登记凭证（未命中时为 null）。
final class RuntimeSettlement {
  /// 以结算结论与命中的凭证创建结果。
  const RuntimeSettlement(this.outcome, this.token);

  final RuntimeSettlementOutcome outcome;
  final RuntimeRequestToken? token;

  /// 是否允许把该结果写入状态。
  bool get isAccepted => outcome == RuntimeSettlementOutcome.accepted;

  /// 晚到、错通道、旧代次和错脚本都必须丢弃，不能写进状态。
  bool get mustDiscard => !isAccepted;
}

/// 在途请求登记表。
///
/// 取消先标记逻辑完成；所有返回都校验 requestId + scriptId + hash +
/// runtimeGeneration，任一项不符即丢弃。
final class RuntimeRequestRegistry {
  final Map<String, RuntimeRequestToken> _host = {};
  final Map<String, RuntimeRequestToken> _http = {};

  /// 宿主通道在途请求数。
  int get pendingHostCount => _host.length;
  /// 脚本 HTTP 子通道在途请求数。
  int get pendingHttpCount => _http.length;
  /// 两张表是否都没有在途请求。
  bool get isEmpty => _host.isEmpty && _http.isEmpty;

  /// 把新发出的请求登记到所属通道表。
  void register(RuntimeRequestToken token) {
    _tableFor(token.channel)[token.requestId] = token;
  }

  /// 判断请求是否仍在指定通道等待返回。
  bool isPending(String requestId, RuntimeRequestChannel channel) =>
      _tableFor(channel).containsKey(requestId);

  /// 取消：移除登记，之后到达的结果按 [RuntimeSettlementOutcome.unknownRequest]
  /// 丢弃。
  RuntimeRequestToken? cancel(String requestId, RuntimeRequestChannel channel) =>
      _tableFor(channel).remove(requestId);

  /// 结算一次返回。只有 [RuntimeSettlementOutcome.accepted] 才移除登记，
  /// 其余情况保留原登记以便诊断重复或迟到的回包。
  RuntimeSettlement settle({
    required RuntimeRequestChannel channel,
    required String requestId,
    required SourceScriptId scriptId,
    required String scriptSha256,
    required int runtimeGeneration,
  }) {
    final own = _tableFor(channel);
    final token = own[requestId];
    if (token == null) {
      final other = _tableFor(_otherChannel(channel))[requestId];
      if (other != null) {
        return RuntimeSettlement(RuntimeSettlementOutcome.wrongChannel, other);
      }
      return const RuntimeSettlement(
        RuntimeSettlementOutcome.unknownRequest,
        null,
      );
    }
    if (token.runtimeGeneration != runtimeGeneration) {
      return RuntimeSettlement(
        RuntimeSettlementOutcome.staleGeneration,
        token,
      );
    }
    if (token.scriptId != scriptId || token.scriptSha256 != scriptSha256) {
      return RuntimeSettlement(
        RuntimeSettlementOutcome.mismatchedScript,
        token,
      );
    }
    own.remove(requestId);
    return RuntimeSettlement(RuntimeSettlementOutcome.accepted, token);
  }

  /// 代次失效（进程死亡、切源、停用）时拒绝该代次全部 pending，
  /// 返回被拒绝的请求供调用方结算为 `SourceCrashed` 或取消。
  List<RuntimeRequestToken> invalidateGeneration(int runtimeGeneration) {
    final rejected = <RuntimeRequestToken>[];
    for (final table in [_host, _http]) {
      table.removeWhere((_, token) {
        if (token.runtimeGeneration != runtimeGeneration) return false;
        rejected.add(token);
        return true;
      });
    }
    return List.unmodifiable(rejected);
  }

  /// 进程回收后清空全部在途请求，含 HTTP 回调与 timer 待处理项。
  List<RuntimeRequestToken> invalidateAll() {
    final rejected = <RuntimeRequestToken>[..._host.values, ..._http.values];
    _host.clear();
    _http.clear();
    return List.unmodifiable(rejected);
  }

  Map<String, RuntimeRequestToken> _tableFor(RuntimeRequestChannel channel) =>
      channel == RuntimeRequestChannel.host ? _host : _http;

  static RuntimeRequestChannel _otherChannel(RuntimeRequestChannel channel) =>
      channel == RuntimeRequestChannel.host
          ? RuntimeRequestChannel.http
          : RuntimeRequestChannel.host;
}
