import 'package:flutter_riverpod/flutter_riverpod.dart';

class DiscoverCategoryNotifier extends Notifier<String> {
  @override
  String build() => '热门';

  void set(String value) => state = value;
}

class DiscoverExpandedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

class DiscoverSourceNotifier extends Notifier<String> {
  @override
  String build() => 'all';

  void set(String value) => state = value;
}

final discoverCategoryProvider =
    NotifierProvider<DiscoverCategoryNotifier, String>(
      DiscoverCategoryNotifier.new,
    );

final discoverExpandedProvider =
    NotifierProvider<DiscoverExpandedNotifier, bool>(
      DiscoverExpandedNotifier.new,
    );

final discoverSourceProvider = NotifierProvider<DiscoverSourceNotifier, String>(
  DiscoverSourceNotifier.new,
);
