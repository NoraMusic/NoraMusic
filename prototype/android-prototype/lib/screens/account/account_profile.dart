import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';

class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({super.key});

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  final _nick = TextEditingController(text: '乐小星');
  final _bio = TextEditingController(text: '在音乐里躲一躲。');

  @override
  void dispose() {
    _nick.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _save() {
    toast('资料已保存:${_nick.text.trim().isEmpty ? '乐小星' : _nick.text.trim()}(演示)');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('个人资料'),
        Center(
          child: Pressable(
            onTap: () => toast('选择图片(原型占位)'),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    gradient: C.accentGrad,
                    shape: BoxShape.circle,
                    boxShadow: C.shadow,
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    '乐',
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 10,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: C.surface2,
                      shape: BoxShape.circle,
                      border: Border.all(color: C.bg, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: AppSvg(
                      '<path d="M4 8h3l2-2h6l2 2h3a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="13" r="3.5"/>',
                      size: 13,
                      color: C.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Center(
          child: Text('点击头像更换', style: ts(11.5, color: C.text2)),
        ),
        const SizedBox(height: 24),
        const SectionTitle('基本资料'),
        const SizedBox(height: 12),
        AccField(
          icon: const AppSvg(
            '<circle cx="12" cy="8" r="4"/><path d="M4 21v-1a8 8 0 0 1 16 0v1"/>',
            size: 16,
          ),
          controller: _nick,
          hint: '昵称',
        ),
        AccField(
          icon: const AppSvg(
            '<path d="M7 7h4v4c0 3-2 5-4 5M13 7h4v4c0 3-2 5-4 5"/>',
            size: 16,
          ),
          controller: _bio,
          hint: '签名',
        ),
        SizedBox(
          width: double.infinity,
          child: AppButton('保存', onTap: _save),
        ),
        const SizedBox(height: 24),
        const SectionTitle('安全'),
        const SizedBox(height: 12),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              Opacity(
                opacity: 0.5,
                child: DspRow(
                  title: 'Passkey 登录',
                  titleExtra: const AppBadge('即将支持'),
                  desc: '免密码,使用系统生物识别登录',
                  trailing: AppSvg(
                    '<path d="M9 6l6 6-6 6"/>',
                    size: 17,
                    color: C.text2,
                  ),
                  onTap: () => toast('Passkey 登录功能暂未开放'),
                ),
              ),
              Opacity(
                opacity: 0.5,
                child: DspRow(
                  title: '两步验证',
                  titleExtra: const AppBadge('即将支持'),
                  desc: '登录时额外验证一次性验证码',
                  trailing: AppSvg(
                    '<path d="M9 6l6 6-6 6"/>',
                    size: 17,
                    color: C.text2,
                  ),
                  onTap: () => toast('两步验证功能暂未开放'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
