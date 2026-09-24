import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class AssistantSettingsScreen extends StatefulWidget {
  const AssistantSettingsScreen({super.key});

  @override
  State<AssistantSettingsScreen> createState() =>
      _AssistantSettingsScreenState();
}

class _AssistantSettingsScreenState extends State<AssistantSettingsScreen> {
  String _provider = 'DeepSeek';
  final _key = TextEditingController(text: 'sk-demo-not-real');
  final _model = TextEditingController(text: 'deepseek-chat');
  bool _obscure = true;

  @override
  void dispose() {
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('AI 设置', trailing: const AppBadge('开发中', kind: 'dev')),
        const SectionTitle('服务商'),
        const SizedBox(height: 10),
        RiseIn(
          index: 0,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in ['DeepSeek', 'OpenAI 兼容', '硅基流动', '自定义'])
                _chip(s),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('接口配置'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: _field(
            '<circle cx="8" cy="15" r="4"/><path d="M10.8 12.2L20 3M15 5l3 3M18 2l2 2"/>',
            _key,
            'API Key',
            obscure: _obscure,
            trailing: Pressable(
              onTap: () => setState(() => _obscure = !_obscure),
              child: AppSvg(
                _obscure
                    ? '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7z"/><circle cx="12" cy="12" r="3"/>'
                    : '<path d="M2 12s3.5-7 10-7c2 0 3.8.8 5.3 1.9M22 12s-3.5 7-10 7c-2 0-3.8-.8-5.3-1.9M3 3l18 18"/>',
                size: 16,
                color: C.text2,
              ),
            ),
          ),
        ),
        RiseIn(
          index: 2,
          child: _field(
            '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M9 9h6v6H9z"/>',
            _model,
            '模型名',
          ),
        ),
        RiseIn(
          index: 3,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: C.ok.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(kRadiusS),
              border: Border.all(color: C.ok.withValues(alpha: 0.25)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: AppSvg(
                    '<rect x="4" y="10" width="16" height="10" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/>',
                    size: 15,
                    color: C.ok,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'API Key 仅存储在本机,已加密存储,不会上传或出现在日志中。',
                    style: ts(12, color: C.text2, height: 1.55),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        RiseIn(
          index: 4,
          child: AppButton('保存配置', onTap: () => toast('AI 配置已保存(演示)')),
        ),
      ],
    );
  }

  Widget _chip(String s) {
    final active = _provider == s;
    return Pressable(
      onTap: () => setState(() => _provider = s),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active ? C.accentGrad : null,
          color: active ? null : C.surface2,
          borderRadius: BorderRadius.circular(999),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          s,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? Colors.white : C.text2,
          ),
        ),
      ),
    );
  }

  Widget _field(
    String icon,
    TextEditingController c,
    String hint, {
    bool obscure = false,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          AppSvg(icon, size: 17, color: C.text2),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: c,
              obscureText: obscure,
              style: ts(14),
              cursorColor: C.accent,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: ts(14, color: C.text2),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }
}
