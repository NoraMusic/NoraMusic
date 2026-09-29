import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/sources/presentation/sources_page.dart';
import 'package:noramusic/infrastructure/lx/lx_runtime_providers.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

import '../../mobile/test/support/catalog_test_doubles.dart';

SourceRecord _record(int index, {String? name}) => SourceRecord(
  id: SourceScriptId(
    '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}',
  ),
  displayName: name ?? '测试音源 $index',
  scriptVersion: '1.2.0',
  scriptSha256: index.toString().padLeft(64, '0'),
  scriptFileName: 'sources/fixture-$index.js',
  importType: SourceImportType.localFile,
  importedAt: DateTime.utc(2026, 9, 26),
);

final _capabilities = {
  SourceCode.kw: const SourceCapability(
    actions: {'musicUrl'},
    qualities: {'128k', 'flac'},
  ),
};

ActiveSourceState _ready(SourceRecord record) => const ActiveSourceState.idle()
    .beginActivation(scriptId: record.id, scriptSha256: record.scriptSha256)
    .handshakeSucceeded(capabilities: _capabilities, at: DateTime.utc(2026));

final class _Records implements SourceRecordStore {
  final records = <SourceRecord>[];

  @override
  Future<List<SourceRecord>> loadAll() async => List.of(records);
  @override
  Future<void> upsert(SourceRecord record) async {
    records.removeWhere((item) => item.id == record.id);
    records.add(record);
  }

  @override
  Future<void> delete(SourceScriptId id) async =>
      records.removeWhere((item) => item.id == id);
  @override
  Future<SourceRecord?> byId(SourceScriptId id) async =>
      records.where((item) => item.id == id).firstOrNull;
  @override
  Future<SourceRecord?> bySha256(String hash) async =>
      records.where((item) => item.scriptSha256 == hash).firstOrNull;
  @override
  Future<int> count() async => records.length;
  @override
  Future<int> demoteStaleReady() async => 0;
}

final class _Files implements ScriptFileStore {
  final deleted = <String>[];
  @override
  Future<void> delete(String name) async => deleted.add(name);
  @override
  Future<String> absolutePath(String name) async => name;
  @override
  Future<String> write(Uint8List bytes, String hash) async =>
      'sources/$hash.js';
}

final class _Picker implements ScriptFileSource {
  int calls = 0;
  @override
  Future<PickedScript?> pick() async {
    calls++;
    return null;
  }
}

final class _Online implements OnlineScriptSource {
  Uri? requested;
  @override
  Future<PickedScript> fetch(
    Uri uri, {
    required CancellationSignal cancellation,
  }) async {
    requested = uri;
    return PickedScript(
      fileName: 'remote.js',
      bytes: Uint8List.fromList(utf8.encode('/*\n * @name URL Source\n */\n')),
    );
  }
}

final class _Gateway implements LxRuntimeGateway {
  int loads = 0;
  int disposals = 0;
  Completer<Map<String, Object?>>? pending;
  SourceException? failure;
  @override
  Stream<RuntimeEvent> get events => const Stream.empty();
  @override
  Future<Map<String, Object?>> loadScript(LoadScriptCommand command) async {
    loads++;
    if (failure != null) throw failure!;
    return pending?.future ??
        {
          'sources': {
            'kw': {
              'type': 'music',
              'actions': ['musicUrl'],
              'qualitys': ['128k', 'flac'],
            },
          },
        };
  }

  @override
  Future<void> disposeRuntime(DisposeRuntimeCommand command) async =>
      disposals++;
  @override
  Future<void> cancelRequest(CancelRequestCommand command) async {}
  @override
  Future<ResolvedUrlEnvelope> requestMusicUrl(RequestMusicUrlCommand command) =>
      throw UnimplementedError('UI tests do not request audio');
}

void main() {
  late _Records records;
  late _Files files;
  late _Picker picker;
  late _Online online;
  late _Gateway gateway;

  setUp(() {
    records = _Records();
    files = _Files();
    picker = _Picker();
    online = _Online();
    gateway = _Gateway();
  });

  Future<ProviderContainer> boot(
    WidgetTester tester, {
    SourceManagerState? snapshot,
    Brightness brightness = Brightness.dark,
    double width = 360,
    double textScale = 1,
    double bottomInset = 0,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        sourceRecordStoreProvider.overrideWithValue(records),
        scriptFileStoreProvider.overrideWithValue(files),
        scriptFileSourceProvider.overrideWithValue(picker),
        onlineScriptSourceProvider.overrideWithValue(online),
        lxRuntimeGatewayProvider.overrideWithValue(gateway),
        musicPlatformStrategiesProvider.overrideWithValue([
          RecordingPlatformStrategy(platform: SourceCode.kw),
        ]),
        if (snapshot != null)
          sourceManagerProvider.overrideWithBuild((_, _) => snapshot),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: brightness == Brightness.dark
              ? NoraTheme.dark
              : NoraTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              padding: EdgeInsets.only(bottom: bottomInset),
            ),
            child: child!,
          ),
          home: const SourcesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  test('source controls retain readable contrast in both themes', () {
    double contrast(Color foreground, Color background) {
      final a = foreground.computeLuminance();
      final b = background.computeLuminance();
      return ((a > b ? a : b) + 0.05) / ((a > b ? b : a) + 0.05);
    }

    for (final theme in [NoraTheme.light, NoraTheme.dark]) {
      final ext = theme.extension<NoraThemeExtension>()!;
      for (final color in ext.sourceActionGradient) {
        expect(contrast(Colors.white, color), greaterThanOrEqualTo(4.5));
      }
      for (final background in ext.sourceBackgroundGradient) {
        final surface = Color.alphaBlend(ext.surface, background);
        expect(contrast(ext.textPrimary, surface), greaterThanOrEqualTo(4.5));
        expect(contrast(ext.textSecondary, surface), greaterThanOrEqualTo(4.5));
        for (final semantic in [ext.success, ext.warning, ext.error]) {
          final foreground = ext.sourceStatusForeground(semantic);
          final badge = Color.alphaBlend(
            foreground.withValues(alpha: 0.08),
            surface,
          );
          expect(contrast(foreground, badge), greaterThanOrEqualTo(4.5));
        }
      }
    }
  });

  testWidgets('assistant and last action stay above shell navigation', (
    tester,
  ) async {
    await boot(tester, bottomInset: 148);
    expect(
      tester.getBottomRight(find.byType(FloatingActionButton)).dy,
      lessThanOrEqualTo(800 - 148 - 16),
    );
    final button = find.byKey(const ValueKey('import-source'));
    await reveal(tester, button);
    expect(tester.getBottomRight(button).dy, lessThanOrEqualTo(800 - 148));
    expect(
      tester
          .getRect(button)
          .overlaps(tester.getRect(find.byType(FloatingActionButton))),
      isFalse,
    );
  });

  testWidgets('quota reached still allows idempotent import', (tester) async {
    records.records.addAll(List.generate(20, (i) => _record(i + 1)));
    await boot(tester);
    final button = find.byKey(const ValueKey('import-source'));
    await reveal(tester, button);
    expect(find.text('20/20'), findsOneWidget);
    expect(tester.widget<NoraPrimaryButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
  });

  testWidgets('online import stores URL source without activating it', (
    tester,
  ) async {
    await boot(tester);
    final button = find.byKey(const ValueKey('import-source-url'));
    await reveal(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'https://example.com/remote.js',
    );
    await tester.tap(find.widgetWithText(FilledButton, '导入').last);
    await tester.pumpAndSettle();
    expect(online.requested.toString(), 'https://example.com/remote.js');
    expect(records.records.single.importType, SourceImportType.url);
    expect(records.records.single.displayName, 'URL Source');
    expect(gateway.loads, 0);
  });

  testWidgets(
    'sections use real platform capabilities and default preference',
    (tester) async {
      final container = await boot(tester);
      expect(find.text('音源与插件'), findsOneWidget);
      expect(find.text('默认平台'), findsOneWidget);
      expect(find.text('内置平台'), findsOneWidget);
      expect(find.text('已接入'), findsOneWidget);
      expect(find.text('未接入'), findsNWidgets(4));
      expect(find.text('正常'), findsNothing);
      expect(container.read(discoverSourceProvider), 'all');
      await tester.tap(find.text('酷我').first);
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).defaultPlatform, 'kw');
      expect(container.read(discoverSourceProvider), 'kw');
      await reveal(tester, find.text('尚未导入自定义源'));
      expect(find.text('0/20'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('import-source')));
      await tester.tap(find.byKey(const ValueKey('import-source')));
      await tester.pumpAndSettle();
      expect(picker.calls, 1);
      expect(find.text('0/20'), findsOneWidget);
    },
  );

  testWidgets(
    'failure skip is independent below auto switch at compact large text',
    (tester) async {
      final container = await boot(tester, width: 360, textScale: 2);
      final skip = find.widgetWithText(ToggleRow, '失败继续下一首');
      await reveal(tester, skip);
      expect(
        tester.getTopLeft(skip).dy,
        greaterThan(
          tester.getTopLeft(find.widgetWithText(ToggleRow, '自动换源')).dy,
        ),
      );
      await tester.tap(
        find.descendant(of: skip, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).skipOnPlaybackFailure, isFalse);
      expect(container.read(settingsProvider).autoSourceSwitchEnabled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switch activates and deactivates; delete requires confirmation',
    (tester) async {
      final record = _record(1);
      records.records.add(record);
      final container = await boot(tester);
      final toggle = find.byKey(ValueKey('source-toggle-${record.id.value}'));
      await reveal(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(gateway.loads, 1);
      expect(container.read(sourceManagerProvider).active.isReady, isTrue);
      expect(find.text('已激活'), findsOneWidget);
      expect(find.text('无损'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(gateway.disposals, 1);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(find.text('已激活'), findsNothing);
      expect(find.text('无损'), findsNothing);

      await reveal(tester, find.text('删除'));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(records.records, hasLength(1));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();
      expect(records.records, isEmpty);
      expect(files.deleted, [record.scriptFileName]);
    },
  );

  testWidgets(
    'failed activation shows retry and diagnostic code, never ready',
    (tester) async {
      final record = _record(1);
      records.records.add(record);
      gateway.failure = const SourceException(
        AppError(
          code: ErrorCodes.sourceInitFailed,
          message: 'Controlled failure',
          cause: 'PRIVATE_FIXTURE_CAUSE',
          kind: AppErrorKind.player,
          retryable: true,
        ),
      );
      await boot(tester);
      final toggle = find.byKey(ValueKey('source-toggle-${record.id.value}'));
      await reveal(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('已激活'), findsNothing);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await reveal(tester, find.text('日志'));
      await tester.tap(find.text('日志'));
      await tester.pumpAndSettle();
      expect(find.textContaining('错误代码：SourceInitFailed'), findsOneWidget);
      expect(find.textContaining('PRIVATE_FIXTURE_CAUSE'), findsNothing);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      gateway.failure = null;
      await reveal(tester, find.text('重试'));
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(gateway.loads, 2);
      expect(find.text('已激活'), findsOneWidget);
    },
  );

  testWidgets('pending handshake disables mutations without hiding status', (
    tester,
  ) async {
    final record = _record(1);
    records.records.add(record);
    gateway.pending = Completer();
    await boot(tester);
    final toggle = find.byKey(ValueKey('source-toggle-${record.id.value}'));
    await reveal(tester, toggle);
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Switch>(toggle).onChanged, isNull);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('激活中'), findsOneWidget);
    expect(
      tester
          .widget<NoraPrimaryButton>(
            find.byKey(const ValueKey('import-source')),
          )
          .onPressed,
      isNull,
    );
    gateway.pending!.complete({
      'sources': {
        'kw': {
          'type': 'music',
          'actions': ['musicUrl'],
          'qualitys': ['128k'],
        },
      },
    });
    await tester.pumpAndSettle();
    expect(find.text('已激活'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final width in [360.0, 800.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('long records at $brightness / $width / $scale', (
          tester,
        ) async {
          final active = _record(1, name: '超长名称音源' * 12);
          final inactive = _record(2).copyWith(
            runtimeStatus: SourceRuntimeStatus.ready,
            capabilities: _capabilities,
            activatedAt: DateTime.utc(2026),
          );
          await boot(
            tester,
            brightness: brightness,
            width: width,
            textScale: scale,
            snapshot: SourceManagerState(
              records: [active, inactive],
              active: _ready(active),
            ),
          );
          expect(tester.takeException(), isNull);
          await reveal(tester, find.text(active.displayName));
          expect(find.text('已激活'), findsOneWidget);
          await reveal(tester, find.text('测试音源 2'));
          final inactiveToggle = find.byKey(
            ValueKey('source-toggle-${inactive.id.value}'),
          );
          expect(tester.widget<Switch>(inactiveToggle).value, isFalse);
          await reveal(tester, find.byKey(const ValueKey('import-source')));
          expect(find.text('音源与插件'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
