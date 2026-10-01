import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// DLNA 投屏扫描状态(P0 演示流程,P2 接入真实 DLNA 发现协议)。
enum CastScanPhase { idle, scanning, done }

class CastScanNotifier extends Notifier<CastScanPhase> {
  int _opToken = 0;

  @override
  CastScanPhase build() => CastScanPhase.idle;

  /// 扫描演示:1.6s 后进入 done;重复触发与迟到结果直接丢弃。
  Future<void> scan() async {
    if (state == CastScanPhase.scanning) return;
    final token = ++_opToken;
    state = CastScanPhase.scanning;
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (token != _opToken) return;
    state = CastScanPhase.done;
  }
}

final castScanProvider = NotifierProvider<CastScanNotifier, CastScanPhase>(
  CastScanNotifier.new,
);

/// DLNA 投屏页(/cast),对应原型 CastScreen 的未连接分支。
/// P0 不伪造发现设备列表:扫描完成后始终为空态 + 演示 NoticeBar。
class CastPage extends ConsumerWidget {
  const CastPage({super.key, this.backFallback = '/profile'});

  final String backFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final phase = ref.watch(castScanProvider);
    final scanning = phase == CastScanPhase.scanning;
    return SubPageScaffold(
      title: 'DLNA 投屏',
      backFallback: backFallback,
      trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
      child: Column(
        children: [
          if (scanning)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: _ScanRipples(),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 16),
            child: Text(
              '确保手机与设备在同一 Wi-Fi 下',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: tokens.colors.textSecondary),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: scanning
                  ? null
                  : () => ref.read(castScanProvider.notifier).scan(),
              child: Text(scanning ? '扫描中…' : '扫描设备'),
            ),
          ),
          if (scanning) ...[
            const SizedBox(height: 14),
            const ProgressLine(),
          ],
          if (phase == CastScanPhase.done) ...[
            const SizedBox(height: 18),
            const SectionTitle('发现的设备'),
            const SizedBox(height: 10),
            const EmptyState(
              title: '未发现设备',
              description: '当前网络下未发现可投屏的 DLNA 设备',
            ),
            const NoticeBar(
              kind: NoticeBarKind.warn,
              text: 'DLNA 发现协议 P2 接入,以上为演示流程',
            ),
          ],
        ],
      ),
    );
  }
}

/// 三圈扩散涟漪扫描动画,还原原型 _ScanRing。
class _ScanRipples extends StatefulWidget {
  const _ScanRipples();

  @override
  State<_ScanRipples> createState() => _ScanRipplesState();
}

class _ScanRipplesState extends State<_ScanRipples>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    const shifts = [0.0, 0.325, 0.65];
    return SizedBox(
      width: 150,
      height: 150,
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            for (final shift in shifts)
              Builder(
                builder: (_) {
                  final p = ((_ctl.value - shift) % 1.0 + 1.0) % 1.0;
                  return Transform.scale(
                    scale: 1 + 0.9 * p,
                    child: Opacity(
                      opacity: (0.8 * (1 - p)).clamp(0.0, 1.0),
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tokens.colors.accent.withValues(alpha: 0.45),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tokens.colors.accent, tokens.colors.accent],
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: tokens.colors.accent.withValues(alpha: 0.5),
                    blurRadius: 24,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
