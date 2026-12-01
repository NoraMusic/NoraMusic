import 'dart:async';
import 'dart:math';

import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';

/// 预取模式下,下一首候选的排列策略。
enum PrefetchPlaybackMode { sequence, listLoop, shuffle, singleLoop }

/// 预取阶段的音轨准备函数签名:解析可播放资源,返回可释放的准备结果。
typedef PreparePlaybackTrack = Future<PlaybackPreparation?> Function(
  Track,
  CancellationSignal,
);

/// 持有后台准备与自动队列交接共用的有限候选计划,自身从不触碰音频引擎。
final class PlaybackPrefetchCoordinator {
  /// 创建协调器;[prepare] 为实际准备函数,[maxCandidates] 限制单轮预取数量。
  PlaybackPrefetchCoordinator({
    required this.prepare,
    Random? random,
    this.maxCandidates = 3,
  }) : _random = random ?? Random();

  final PreparePlaybackTrack prepare;
  final Random _random;
  final int maxCandidates;
  _PrefetchPlan? _plan;
  Future<void>? _running;
  CancellationSignal? _runningCancellation;
  var _nextPlanId = 0;

  /// 当前是否存在候选计划。
  bool get hasPlan => _plan != null;

  /// 在不要求已有正在播放曲目时启动准备计划。
  ///
  /// 用于队列或曲库视图组装阶段:只准备最靠前的候选,不触碰音频引擎。
  void prime({required List<Track> tracks, required int queueRevision}) {
    if (tracks.isEmpty) {
      invalidate();
      return;
    }
    final candidates = <Track>[];
    final seen = <String>{};
    for (final track in tracks) {
      if (seen.add(track.key.toString())) candidates.add(track);
    }
    final old = _plan;
    if (old != null &&
        old.queueRevision == queueRevision &&
        old.currentKey == null &&
        _sameCandidates(old.candidates, candidates)) {
      return;
    }
    _cancelRunning();
    _releaseReady();
    _plan = _PrefetchPlan(
      id: ++_nextPlanId,
      queueRevision: queueRevision,
      currentKey: null,
      mode: PrefetchPlaybackMode.sequence,
      candidates: candidates,
    );
  }

  /// 现有计划是否正好针对 [current] 与 [queueRevision],用于避免重复同步。
  bool hasPlanFor({required Track current, required int queueRevision}) {
    final active = _plan;
    return active != null &&
        active.queueRevision == queueRevision &&
        active.currentKey == current.key.toString();
  }

  /// 依据当前队列、正在播放曲目与播放模式重建候选计划。
  ///
  /// 计划参数未变时直接复用;否则取消进行中的准备并释放已就绪结果。
  /// 候选顺序按模式确定:顺序/列表循环从当前曲之后排列,列表循环回绕队首,
  /// 随机模式在去重队列中排除当前曲后打乱,单曲循环只保留当前曲。
  void sync({
    required List<Track> queue,
    required Track? current,
    required PrefetchPlaybackMode mode,
    required int queueRevision,
  }) {
    if (current == null || queue.isEmpty) {
      invalidate();
      return;
    }
    final currentKey = current.key.toString();
    final old = _plan;
    if (old != null &&
        old.queueRevision == queueRevision &&
        old.currentKey == currentKey &&
        old.mode == mode) {
      return;
    }
    _cancelRunning();
    _releaseReady();
    final unique = <String, Track>{
      for (final track in queue) track.key.toString(): track,
    };
    final ordered = <Track>[];
    final currentIndex = queue.indexWhere((track) => track.key == current.key);
    switch (mode) {
      case PrefetchPlaybackMode.singleLoop:
        ordered.add(current);
      case PrefetchPlaybackMode.sequence:
        ordered.addAll(queue.skip(currentIndex < 0 ? 0 : currentIndex + 1));
      case PrefetchPlaybackMode.listLoop:
        final start = currentIndex < 0 ? 0 : currentIndex + 1;
        ordered.addAll(queue.skip(start));
        ordered.addAll(queue.take(start));
      case PrefetchPlaybackMode.shuffle:
        ordered.addAll(
          unique.values.where((track) => track.key != current.key),
        );
        ordered.shuffle(_random);
    }
    final deduplicated = <String>{};
    final candidates = [
      for (final track in ordered)
        if (deduplicated.add(track.key.toString())) track,
    ];
    _plan = _PrefetchPlan(
      id: ++_nextPlanId,
      queueRevision: queueRevision,
      currentKey: currentKey,
      mode: mode,
      candidates: candidates,
    );
  }

  /// 作废当前计划:取消进行中的准备、释放已就绪结果并清空计划。
  void invalidate() {
    _cancelRunning();
    _releaseReady();
    _plan = null;
  }

  /// 暂停时取消预热并归还文件租约，保留候选顺序供恢复播放使用。
  void pause() {
    _cancelRunning();
    _releaseReady();
  }

  /// 取消正在运行的准备任务并丢弃其完成信号。
  void _cancelRunning() {
    _runningCancellation?.cancel();
    _runningCancellation = null;
    _running = null;
  }

  /// 启动一轮后台预取;同一轮复用进行中的任务,不重复发起。
  Future<void> warm() {
    final active = _plan;
    if (active == null || active.candidates.isEmpty) return Future.value();
    final running = _running;
    if (running != null) return running;
    final cancellation = CancellationSignal();
    _runningCancellation = cancellation;
    final future = _run(active, cancellation);
    _running = future;
    return future.whenComplete(() {
      if (identical(_running, future)) _running = null;
      if (identical(_runningCancellation, cancellation)) {
        _runningCancellation = null;
      }
    });
  }

  /// 领取自动播放的下一个候选;失败或暂无结果的候选会先被消耗掉再返回下一首。
  (Track, PlaybackPreparation?)? claimNext({bool skipFailed = true}) {
    final active = _plan;
    if (active == null) return null;
    while (active.cursor < active.candidates.length) {
      final track = active.candidates[active.cursor++];
      final key = track.key.toString();
      if (active.failed.contains(key) && skipFailed) continue;
      final prepared = active.ready.remove(key);
      active.failed.remove(key);
      return (track, prepared);
    }
    return null;
  }

  /// 取出指定曲目已就绪的准备结果;命中时把游标推进到该曲之后。
  PlaybackPreparation? takePreparedFor(Track track) {
    final active = _plan;
    if (active == null) return null;
    final key = track.key.toString();
    final preparation = active.ready.remove(key);
    if (preparation == null) return null;
    final index = active.candidates.indexWhere(
      (candidate) => candidate.key == track.key,
    );
    if (index >= active.cursor) active.cursor = index + 1;
    return preparation;
  }

  /// 单轮后台预取:最多准备 [maxCandidates] 首,一旦有结果就绪即停止。
  ///
  /// 准备超时 8 秒;取消、计划换代或结果为空时释放资源,失败候选记入
  /// failed 并跳过,避免同一轮反复卡在无法解析的曲目上。
  Future<void> _run(
    _PrefetchPlan active,
    CancellationSignal cancellation,
  ) async {
    if (active.ready.isNotEmpty) return;
    var attempted = 0;
    while (attempted < maxCandidates && active.isCurrent(_plan)) {
      final candidate = active.peekUnprepared();
      if (candidate == null) return;
      attempted++;
      final key = candidate.key.toString();
      try {
        final preparation = await prepare(
          candidate,
          cancellation,
        ).timeout(const Duration(seconds: 8));
        if (cancellation.isCancelled || !active.isCurrent(_plan)) {
          preparation?.release();
          return;
        }
        if (preparation == null) {
          active.failed.add(key);
          active.advancePast(candidate);
          continue;
        }
        active.ready[key] = preparation;
        return;
      } catch (_) {
        if (cancellation.isCancelled || !active.isCurrent(_plan)) return;
        active.failed.add(key);
        active.advancePast(candidate);
      }
    }
  }

  /// 判断两个候选列表按键与顺序完全一致,用于 prime 时复用旧计划。
  bool _sameCandidates(List<Track> a, List<Track> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index].key != b[index].key) return false;
    }
    return true;
  }

  /// 释放并清空计划中所有已就绪的准备结果,归还其持有的资源。
  void _releaseReady() {
    final active = _plan;
    if (active == null) return;
    for (final preparation in active.ready.values) {
      preparation.release();
    }
    active.ready.clear();
  }
}

/// 一代候选计划:记录候选顺序、消费游标与准备结果,换代后旧实例立即失效。
final class _PrefetchPlan {
  /// 构造一代候选计划;[id] 单调自增,用于判断计划是否仍是当前代。
  _PrefetchPlan({
    required this.id,
    required this.queueRevision,
    required this.currentKey,
    required this.mode,
    required this.candidates,
  });

  final int id;
  final int queueRevision;
  final String? currentKey;
  final PrefetchPlaybackMode mode;
  final List<Track> candidates;
  // 本轮准备失败或无结果的曲目键,claimNext 默认跳过。
  final failed = <String>{};
  // 已就绪的准备结果,按曲目键存放,消费一次即移除。
  final ready = <String, PlaybackPreparation>{};
  // 候选列表中下一个待消费位置。
  var cursor = 0;

  /// 是否已有可交接的准备结果。
  bool get hasReady => ready.isNotEmpty;

  /// 判断自身是否仍是协调器持有的当前计划(引用与代次双重校验)。
  bool isCurrent(_PrefetchPlan? other) =>
      identical(this, other) && id == other?.id;

  /// 从游标起向后找第一首未准备且未失败的候选,没有则返回 null。
  Track? peekUnprepared() {
    for (var index = cursor; index < candidates.length; index++) {
      final track = candidates[index];
      final key = track.key.toString();
      if (!failed.contains(key) && !ready.containsKey(key)) return track;
    }
    return null;
  }

  /// 把游标推进到指定候选之后,已消费过的候选不回退游标。
  void advancePast(Track candidate) {
    final index = candidates.indexWhere(
      (track) => track.key == candidate.key,
      cursor,
    );
    if (index >= cursor) cursor = index + 1;
  }
}
