import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int _par = 2;
  Timer? _timer;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    // 进度推进:900ms 一跳,受并行数限制
    _timer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      final running = appState.dlTasks
          .where((t) => t.status == DlStatus.downloading)
          .take(_par)
          .toList();
      DownloadTask? finished;
      for (final t in running) {
        t.progress = min(100, t.progress + 2 + _rng.nextInt(5));
        if (t.progress >= 100) {
          t.status = DlStatus.done;
          finished = t;
        }
      }
      if (!mounted) return;
      setState(() {});
      if (finished != null) {
        toast('下载完成:${findSong(finished.songId)?.title ?? ''}');
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _parStep(int d) {
    setState(() => _par = (_par + d).clamp(1, 5));
    toast('并行下载数:$_par');
  }

  Future<void> _remove(DownloadTask t) async {
    final s = findSong(t.songId);
    final ok = await showAppDialog(
      context,
      title: '删除下载任务',
      message:
          '将移除「${s?.title ?? ''}」的下载记录${t.status == DlStatus.done ? '与本地文件' : ''}。',
    );
    if (ok == true && mounted) {
      setState(() => appState.dlTasks.remove(t));
      toast('已删除下载任务');
    }
  }

  Future<void> _clear() async {
    final ok = await showAppDialog(
      context,
      title: '清空下载记录',
      message: '将清除已完成与失败的记录,进行中的任务不受影响。',
    );
    if (ok == true && mounted) {
      setState(
        () => appState.dlTasks.removeWhere(
          (t) => t.status != DlStatus.downloading,
        ),
      );
      toast('下载记录已清空');
    }
  }

  @override
  Widget build(BuildContext context) {
    final act = appState.dlTasks
        .where(
          (t) =>
              t.status == DlStatus.downloading || t.status == DlStatus.paused,
        )
        .toList();
    final fail = appState.dlTasks
        .where((t) => t.status == DlStatus.failed)
        .toList();
    final done = appState.dlTasks
        .where((t) => t.status == DlStatus.done)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('下载管理'),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          margin: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Text('并行', style: ts(12.5, color: C.text2)),
              const SizedBox(width: 10),
              Container(
                decoration: BoxDecoration(
                  color: C.surface2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    _stepBtn('−', () => _parStep(-1)),
                    SizedBox(
                      width: 26,
                      child: Text(
                        '$_par',
                        textAlign: TextAlign.center,
                        style: numTs(13, w: FontWeight.w700),
                      ),
                    ),
                    _stepBtn('+', () => _parStep(1)),
                  ],
                ),
              ),
              const Spacer(),
              Pressable(
                onTap: () => go('audio-effects'),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text('音质:无损 ›', style: ts(12.5, color: C.text2)),
                ),
              ),
              const SizedBox(width: 10),
              Pressable(
                onTap: _clear,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text('清空', style: ts(12.5, color: C.danger)),
                ),
              ),
            ],
          ),
        ),
        SectionTitle(
          '下载中',
          trailing: Text('${act.length}', style: numTs(12, color: C.text2)),
        ),
        if (act.isEmpty)
          _none('暂无进行中的任务')
        else
          for (final t in act)
            _DlTaskCard(
              task: t,
              onChanged: () => setState(() {}),
              onRemove: () => _remove(t),
            ),
        SectionTitle(
          '失败',
          trailing: Text('${fail.length}', style: numTs(12, color: C.text2)),
        ),
        if (fail.isEmpty)
          _none('暂无失败任务')
        else
          for (final t in fail)
            _DlTaskCard(
              task: t,
              onChanged: () => setState(() {}),
              onRemove: () => _remove(t),
            ),
        SectionTitle(
          '已完成',
          trailing: Text('${done.length}', style: numTs(12, color: C.text2)),
        ),
        if (done.isEmpty)
          _none('暂无已完成下载')
        else
          for (final t in done)
            _DlTaskCard(
              task: t,
              onChanged: () => setState(() {}),
              onRemove: () => _remove(t),
            ),
      ],
    );
  }

  Widget _stepBtn(String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: Text(label, style: ts(15, w: FontWeight.w700)),
        ),
      ),
    );
  }

  Widget _none(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
      child: Text(text, style: ts(12, color: C.text2)),
    );
  }
}

class _DlTaskCard extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  const _DlTaskCard({
    required this.task,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final s = findSong(task.songId);
    final downloading = task.status == DlStatus.downloading;
    final paused = task.status == DlStatus.paused;
    final failed = task.status == DlStatus.failed;
    final done = task.status == DlStatus.done;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CoverArt(
                song: s,
                colors: s?.cover,
                title: s?.title ?? '',
                size: 44,
                fontSize: 17,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s?.title ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(15, w: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${s?.artist ?? ''} · ${task.quality} · ${task.size}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: numTs(12, color: C.text2),
                    ),
                  ],
                ),
              ),
              AppBadge(
                done
                    ? '完成'
                    : failed
                    ? '失败'
                    : paused
                    ? '已暂停'
                    : '下载中',
                kind: done
                    ? 'ok'
                    : failed
                    ? 'blocked'
                    : 'dev',
              ),
            ],
          ),
          if (!done) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 5,
                        child: Stack(
                          children: [
                            Container(color: C.surface2),
                            AnimatedFractionallySizedBox(
                              duration: const Duration(milliseconds: 800),
                              widthFactor: task.progress / 100,
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: failed ? null : C.accentGrad,
                                  color: failed ? C.danger : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    child: Text(
                      '${task.progress.round()}%',
                      textAlign: TextAlign.right,
                      style: numTs(11, color: C.text2),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('网络错误,下载中断', style: ts(11, color: C.danger)),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                if (downloading || paused) ...[
                  _op(paused ? '继续' : '暂停', () {
                    task.status = paused
                        ? DlStatus.downloading
                        : DlStatus.paused;
                    onChanged();
                    toast(paused ? '继续下载' : '已暂停下载');
                  }),
                  const SizedBox(width: 8),
                  _op('取消', onRemove, danger: true),
                ] else if (failed) ...[
                  _op('重试', () {
                    task.status = DlStatus.downloading;
                    task.progress = 0;
                    onChanged();
                    toast('已重新加入下载队列');
                  }),
                  const SizedBox(width: 8),
                  _op('删除记录', onRemove, danger: true),
                ] else ...[
                  _op('定位文件', () {
                    toast(
                      '/storage/emulated/0/NovaMusic/Download/${s?.title ?? ''}.flac',
                    );
                  }),
                  const SizedBox(width: 8),
                  _op('删除记录', onRemove, danger: true),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _op(String label, VoidCallback onTap, {bool danger = false}) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: C.surface2,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: ts(
              12,
              w: FontWeight.w600,
              color: danger ? C.danger : C.text,
            ),
          ),
        ),
      ),
    );
  }
}

// 带动画的宽度FractionallySizedBox
class AnimatedFractionallySizedBox extends ImplicitlyAnimatedWidget {
  final double widthFactor;
  final Widget child;
  const AnimatedFractionallySizedBox({
    super.key,
    required this.widthFactor,
    required this.child,
    required super.duration,
  });

  @override
  ImplicitlyAnimatedWidgetState<AnimatedFractionallySizedBox> createState() =>
      _AnimatedFsbState();
}

class _AnimatedFsbState
    extends AnimatedWidgetBaseState<AnimatedFractionallySizedBox> {
  Tween<double>? _tween;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _tween = visitor(
      _tween,
      widget.widthFactor,
      (v) => Tween<double>(begin: v as double),
    ) as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: _tween?.evaluate(animation) ?? widget.widthFactor,
      child: widget.child,
    );
  }
}
