import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

void Function(String msg)? _toastImpl;

// 全局 toast:底部 170px,玻璃胶囊,1800ms 自动消失
void toast(String msg) => _toastImpl?.call(msg);

class ToastHost extends StatefulWidget {
  final Widget child;
  const ToastHost({super.key, required this.child});

  @override
  State<ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<ToastHost> {
  String? _msg;
  bool _show = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _toastImpl = _onToast;
  }

  @override
  void dispose() {
    if (_toastImpl == _onToast) _toastImpl = null;
    _timer?.cancel();
    super.dispose();
  }

  void _onToast(String msg) {
    _timer?.cancel();
    setState(() {
      _msg = msg;
      _show = true;
    });
    _timer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _show = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned(
          left: 0,
          right: 0,
          bottom: 170,
          child: IgnorePointer(
            child: Center(
              child: AnimatedOpacity(
                opacity: _show ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                curve: kEase,
                child: AnimatedSlide(
                  offset: _show ? Offset.zero : const Offset(0, 0.35),
                  duration: const Duration(milliseconds: 250),
                  curve: kEase,
                  child: _msg == null
                      ? const SizedBox.shrink()
                      : Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.82,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: C.glass,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: C.glassBorder),
                            boxShadow: C.shadow,
                          ),
                          child: Text(
                            _msg!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(13, w: FontWeight.w500),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
