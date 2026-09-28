import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';

/// Shared action lifecycle; navigation cancels transport and ignores late results.
abstract class ActionPageState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  ServiceCall? active;
  String? message;
  bool get busy => active != null;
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

  void cancel() {
    active?.cancel();
    setState(() {
      message = '已取消';
    });
  }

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
  Future<bool> confirm(String title, String content) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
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
  @override
  void dispose() {
    active?.cancel();
    super.dispose();
  }
}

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
