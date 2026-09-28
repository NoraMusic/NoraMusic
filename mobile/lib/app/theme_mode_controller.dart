import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final mode = ref
        .read(libraryPersistenceProvider)
        .read('theme-mode')?['mode'];
    return ThemeMode.values.where((value) => value.name == mode).firstOrNull ??
        ThemeMode.dark;
  }

  void toggle(Brightness current) {
    setMode(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
  }

  void setMode(ThemeMode mode) {
    state = mode;
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write('theme-mode', {'mode': mode.name})
          .catchError((Object _) {}),
    );
  }
}
