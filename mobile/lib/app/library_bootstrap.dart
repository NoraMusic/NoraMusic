import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// Hydrate before exposing mutable controllers, so an empty first frame cannot
/// overwrite the previous process's library.
class LibraryBootstrap extends StatefulWidget {
  const LibraryBootstrap({super.key, required this.builder});
  final Widget Function(LibraryPersistence) builder;
  @override
  State<LibraryBootstrap> createState() => _LibraryBootstrapState();
}

class _LibraryBootstrapState extends State<LibraryBootstrap> {
  LibraryPersistence? _store;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = LibraryPersistence(
      CloudStore(driftDatabase(name: 'nora_library')),
    );
    try {
      await store.initialize();
      if (!mounted) {
        store.dispose();
        return;
      }
      setState(() => _store = store);
    } catch (_) {
      store.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _store?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) {
      return widget.builder(store);
    }
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: _failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('本地音乐库读取失败，原有数据未被覆盖'),
                    TextButton(
                      onPressed: () {
                        setState(() => _failed = false);
                        _load();
                      },
                      child: const Text('重试'),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      ),
    );
  }
}
