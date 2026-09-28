import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/router.dart';
import 'screens/registry.dart';
import 'screens/sheets/all_sheets.dart';
import 'state/app_state.dart';
import 'theme/tokens.dart';
import 'widgets/ambient.dart';
import 'widgets/chrome.dart';
import 'widgets/dialog.dart';
import 'widgets/toast.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  registerAllSheets();
  runApp(const NoraApp());
}

class NoraApp extends StatefulWidget {
  const NoraApp({super.key});

  @override
  State<NoraApp> createState() => _NoraAppState();
}

class _NoraAppState extends State<NoraApp> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
    router.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    router.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final dark =
        appState.themeMode == 'dark' ||
        (appState.themeMode == 'system' && platformDark);
    C = dark ? AppColors.dark : AppColors.light;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
    return MaterialApp(
      title: 'NoraMusic',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      ),
      home: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(appState.fontScale)),
        child: ToastHost(child: _Shell(dark: dark)),
      ),
    );
  }
}

class _Shell extends StatelessWidget {
  final bool dark;
  const _Shell({required this.dark});

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final chromeHidden = router.chromeHidden;
    final chromeClearance = chromeHidden ? 0.0 : 160 + bottomPad;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (router.current == 'lt-room') {
          final ok = await showAppDialog(
            context,
            title: '退出房间?',
            message: '退出后将恢复个人播放,不再接收房间内的同步进度。',
          );
          if (ok == true && context.mounted) {
            appState.leaveRoom();
            go('together');
          }
          return;
        }
        if (router.canGoBack) {
          router.back();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Container(
          decoration: BoxDecoration(gradient: C.bgGrad),
          child: Stack(
            children: [
              const AmbientBlobs(),
              // 当前屏幕(进入动画:opacity + translateX(20→0) .25s)
              Positioned.fill(
                bottom: chromeClearance,
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  removeBottom: true,
                  child: Padding(
                    padding: EdgeInsets.only(top: topPad),
                    child: KeyedSubtree(
                      key: ValueKey('${router.current}#${router.epoch}'),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 250),
                        curve: kEase,
                        builder: (context, v, child) => Opacity(
                          opacity: v,
                          child: Transform.translate(
                            offset: Offset(20 * (1 - v), 0),
                            child: child,
                          ),
                        ),
                        child: buildScreen(router.current),
                      ),
                    ),
                  ),
                ),
              ),
              if (!chromeHidden)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: chromeClearance,
                  height: 18,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [C.bg.withValues(alpha: 0), C.bg],
                        ),
                      ),
                    ),
                  ),
                ),
              // 全局 chrome:底部导航 + 迷你播放条 + AI 悬浮球
              if (!chromeHidden) ...[
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 14 + bottomPad,
                  child: BottomNav(),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 90 + bottomPad,
                  child: MiniPlayer(),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: bottomPad, top: topPad),
                    child: AiFab(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
