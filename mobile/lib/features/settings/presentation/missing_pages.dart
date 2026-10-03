import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// Shared status page for settings that must not simulate a successful action.
class CapabilityStatusPage extends StatelessWidget {
  const CapabilityStatusPage({
    super.key,
    required this.title,
    required this.capability,
    required this.description,
    this.backFallback = '/settings',
    this.details,
  });

  final String title;
  final String capability;
  final String description;
  final String backFallback;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final unavailable = details != null;
    return SubPageScaffold(
      title: title,
      backFallback: backFallback,
      trailing: NoraBadge(
        unavailable ? '暂不可用' : '未接入',
        kind: unavailable ? NoraBadgeKind.dev : NoraBadgeKind.blocked,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBar(
            kind: unavailable ? NoticeBarKind.warn : NoticeBarKind.info,
            icon: unavailable ? Icons.cloud_off_outlined : Icons.info_outline,
            text: unavailable
                ? '“$capability”当前不可用，配置或服务恢复后会在此处显示真实状态。'
                : '“$capability”尚未接入当前客户端能力。',
          ),
          const SizedBox(height: 18),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(description, style: Theme.of(context).textTheme.bodyLarge),
                if (details != null) ...[
                  const SizedBox(height: 12),
                  Text(details!, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// LX 同步没有客户端同步服务时只展示真实能力状态，不伪造连接结果。
class LxSyncPage extends StatelessWidget {
  const LxSyncPage({super.key});

  @override
  Widget build(BuildContext context) => const CapabilityStatusPage(
    title: 'LX 同步',
    capability: 'LX 同步服务',
    description: '加密同步连接尚未接入。',
    details: '当前不会创建连接、写入同步记录或展示演示差异。',
  );
}

/// 目录监听依赖系统文件观察器和 SAF 授权，服务未接入时保持只读说明。
class DirectoriesPage extends StatelessWidget {
  const DirectoriesPage({super.key});

  @override
  Widget build(BuildContext context) => const CapabilityStatusPage(
    title: '目录监听',
    capability: '目录监听服务',
    description: '目录扫描仍可通过本地音乐页手动刷新。',
    details: '自动监听、SAF 授权和定时重扫尚未接入，因此页面不提供假开关或假成功提示。',
  );
}
