import 'package:flutter/material.dart';

class AppRoute {
  final String name;
  final Object? arguments;
  const AppRoute(this.name, {this.arguments});
}

// 仿原型 hash 路由的 screen 栈
class AppRouter extends ChangeNotifier {
  static const tabs = ['discover', 'library', 'together', 'profile'];
  static const noChrome = {'player', 'drive-mode'};

  final List<AppRoute> _stack = [const AppRoute('discover')];
  int _epoch = 0; // 每次导航 +1,驱动进入动画

  String get current => _stack.last.name;
  Object? get arguments => _stack.last.arguments;
  int get epoch => _epoch;
  bool get canGoBack => _stack.length > 1;
  bool get chromeHidden => noChrome.contains(current);
  String? get activeTab {
    for (final route in _stack.reversed) {
      if (tabs.contains(route.name)) return route.name;
    }
    return null;
  }

  void go(String id, {Object? arguments}) {
    if (tabs.contains(id)) {
      goTab(id);
      return;
    }
    if (current == id && this.arguments == arguments) return;
    _stack.add(AppRoute(id, arguments: arguments));
    _epoch++;
    notifyListeners();
  }

  void goTab(String id) {
    if (_stack.length == 1 && _stack.first.name == id) return;
    _stack
      ..clear()
      ..add(AppRoute(id));
    _epoch++;
    notifyListeners();
  }

  void back() {
    if (_stack.length > 1) {
      _stack.removeLast();
      _epoch++;
      notifyListeners();
    }
  }
}

final router = AppRouter();

void go(String id, {Object? arguments}) => router.go(id, arguments: arguments);
void back() => router.back();
