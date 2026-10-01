import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// 听歌识曲页(/recognition),对应原型 RecognitionScreen 的初始态。
/// P0 未接入第三方识曲服务:识别按钮仅提示不可用,不伪造识别结果与历史。
class RecognitionPage extends StatelessWidget {
  const RecognitionPage({super.key, this.backFallback = '/profile'});

  final String backFallback;

  static const _unavailableText = '识曲服务未配置,P2 客户端直连第三方识曲服务后开放';

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return SubPageScaffold(
      title: '听歌识曲',
      backFallback: backFallback,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 30, 0, 12),
            child: Column(
              children: [
                Semantics(
                  button: true,
                  enabled: false,
                  label: '开始识别',
                  child: GestureDetector(
                    onTap: () {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(content: Text(_unavailableText)),
                        );
                    },
                    child: Opacity(
                      opacity: 0.6,
                      child: SizedBox(
                        width: 228,
                        height: 228,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            _rippleRing(tokens, 228, 0.18),
                            _rippleRing(tokens, 170, 0.3),
                            Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [tokens.colors.accent, tokens.colors.accent],
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: tokens.colors.accent.withValues(alpha: 0.45),
                                    blurRadius: 36,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.mic_none_rounded,
                                size: 40,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: Text(
                    '点击开始识别',
                    style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const NoticeBar(
            kind: NoticeBarKind.warn,
            text: _unavailableText,
            trailing: NoraBadge('暂不可用', kind: NoraBadgeKind.blocked),
          ),
          const SizedBox(height: 18),
          const SectionTitle('识别历史'),
          const SizedBox(height: 10),
          PanelCard(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  '暂无识别记录',
                  style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              '未配置服务 / 未授权麦克风 / 识别超时 三种状态将在此分别提示',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: tokens.colors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rippleRing(NoraThemeTokens tokens, double size, double alpha) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: tokens.colors.accent.withValues(alpha: alpha),
          width: 2,
        ),
      ),
    );
  }
}
