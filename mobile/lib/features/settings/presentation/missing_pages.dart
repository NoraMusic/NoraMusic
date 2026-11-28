import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_fixed_header_layout.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// 设置项共用的能力状态页:依赖的能力尚未接入或暂不可用时,展示真实状态说明,
/// 绝不模拟操作成功。
class CapabilityStatusPage extends StatelessWidget {
  /// 创建能力状态页。
  const CapabilityStatusPage({
    super.key,
    required this.title,
    required this.capability,
    required this.description,
    this.backFallback = '/settings',
    this.details,
    this.useFixedHeader = false,
  });

  /// 页面标题。
  final String title;
  /// 能力名称,用于状态提示文案。
  final String capability;
  /// 功能说明正文。
  final String description;
  /// 返回栈为空时的兜底路由。
  final String backFallback;
  /// 不可用原因详情;非空表示"暂不可用",为空表示"未接入"。
  final String? details;

  /// 标题栏置于滚动内容上方。
  final bool useFixedHeader;

  @override
  Widget build(BuildContext context) {
    final unavailable = details != null;
    final status = NoraBadge(
      unavailable ? '暂不可用' : '未接入',
      kind: unavailable ? NoraBadgeKind.dev : NoraBadgeKind.blocked,
    );
    final content = Column(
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
    );
    if (useFixedHeader) {
      return Scaffold(
        body: NoraPageBackdrop(
          child: NoraFixedHeaderLayout(
            header: SubPageTop(
              title: title,
              backFallback: backFallback,
              trailing: status,
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 190),
              children: [content],
            ),
          ),
        ),
      );
    }
    return SubPageScaffold(
      title: title,
      backFallback: backFallback,
      trailing: status,
      child: content,
    );
  }
}

/// 目录监听依赖系统文件观察器和 SAF 授权，服务未接入时保持只读说明。
class DirectoriesPage extends StatelessWidget {
  /// 创建目录监听页(复用能力状态页)。
  const DirectoriesPage({super.key});

  @override
  Widget build(BuildContext context) => const CapabilityStatusPage(
    title: '目录监听',
    capability: '目录监听服务',
    description: '目录扫描仍可通过本地音乐页手动刷新。',
    details: '自动监听、SAF 授权和定时重扫尚未接入，因此页面不提供假开关或假成功提示。',
  );
}
