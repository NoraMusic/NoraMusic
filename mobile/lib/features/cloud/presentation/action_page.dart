import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';

/// 云服务操作页的共享状态基类：同一时刻只允许一个操作在执行。
/// 导航离开（页面销毁）会取消传输，晚到的结果被忽略，不再回写 UI。
abstract class ActionPageState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  /// 当前进行中的服务调用；为空表示空闲。
  ServiceCall? active;
  /// 最近一次操作的结果或失败提示文案。
  String? message;
  /// 是否有操作正在进行，用于互斥地禁用按钮。
  bool get busy => active != null;
  /// 执行一次带超时的服务操作；已有操作进行时重复调用直接忽略。
  /// 失败文案仅在当前调用仍是 active 时展示，避免被后续操作的结果覆盖。
  Future<void> run(
    Future<void> Function(ServiceCall) action, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (busy) return;
    final call = ServiceCall(timeout: timeout);
    setState(() {
      active = call;
      message = null;
    });
    try {
      await action(call);
    } catch (e) {
      if (mounted && identical(active, call)) message = failureText(e);
    } finally {
      call.finish();
      if (mounted && identical(active, call)) setState(() => active = null);
    }
  }

  /// 取消进行中的操作并终止底层传输，界面提示"已取消"。
  void cancel() {
    active?.cancel();
    setState(() {
      message = '已取消';
    });
  }

  /// 通用操作状态区：进行中显示进度条与取消按钮，结束后显示结果文案。
  Widget actionStatus() => Column(
    children: [
      if (busy)
        Row(
          children: [
            const Expanded(child: LinearProgressIndicator()),
            IconButton(
              tooltip: '取消',
              onPressed: cancel,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      if (message != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(message!, key: const ValueKey('action-message')),
        ),
    ],
  );
  /// 破坏性操作前的二次确认对话框；取消或滑动关闭都视为 false。
  Future<bool> confirm(String title, String content) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => NoraGlassDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
  /// 页面销毁时取消未完成的请求，保证离开后不会再有回调触达本状态。
  @override
  void dispose() {
    active?.cancel();
    super.dispose();
  }
}

/// 服务器与账号表单的通用输入框；secret 为 true 时按密码处理，关闭纠错与联想。
Widget serviceField(
  TextEditingController controller,
  String label, {
  bool secret = false,
  int lines = 1,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: TextField(
    controller: controller,
    obscureText: secret,
    autocorrect: !secret,
    enableSuggestions: !secret,
    maxLines: lines,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  ),
);
