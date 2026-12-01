import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _motionEnvironmentProvider =
    NotifierProvider.autoDispose<
      _MotionEnvironment,
      ({bool foreground, bool reduceMotion})
    >(_MotionEnvironment.new);

class _MotionEnvironment
    extends Notifier<({bool foreground, bool reduceMotion})>
    with WidgetsBindingObserver {
  @override
  ({bool foreground, bool reduceMotion}) build() {
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    final lifecycle = binding.lifecycleState;
    return (
      foreground: lifecycle == null || lifecycle == AppLifecycleState.resumed,
      reduceMotion:
          binding.platformDispatcher.accessibilityFeatures.reduceMotion,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    state = (
      foreground: lifecycle == AppLifecycleState.resumed,
      reduceMotion: state.reduceMotion,
    );
  }

  @override
  void didChangeAccessibilityFeatures() {
    state = (
      foreground: state.foreground,
      reduceMotion: WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .reduceMotion,
    );
  }
}

bool noraIsVisible(BuildContext context, WidgetRef ref) =>
    TickerMode.valuesOf(context).enabled &&
    (ModalRoute.isCurrentOf(context) ?? true) &&
    ref.watch(_motionEnvironmentProvider.select((state) => state.foreground));

bool noraAllowsMotion(BuildContext context, WidgetRef ref) =>
    noraIsVisible(context, ref) &&
    !MediaQuery.disableAnimationsOf(context) &&
    !ref.watch(
      _motionEnvironmentProvider.select((state) => state.reduceMotion),
    );
