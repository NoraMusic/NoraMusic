import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/settings/presentation/car_bluetooth_entry.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/infrastructure/audio/car_bluetooth_gateway.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

void main() {
  for (final (size, tokens) in [
    (const Size(375, 667), noraLightTokens),
    (const Size(667, 375), noraDarkTokens),
  ]) {
    testWidgets('selects a vehicle and can turn it off at ${size.width}px', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final bluetooth = _Bluetooth();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [carBluetoothGatewayProvider.overrideWithValue(bluetooth)],
          child: MaterialApp(
            theme: ThemeData(
              brightness: tokens.brightness,
              extensions: [tokens],
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(1.65),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const Scaffold(body: CarBluetoothEntry()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.widgetWithText(EntryRow, '车载蓝牙自动播放');
      expect(find.text('关闭 · 选择已配对的车机'), findsOneWidget);

      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_Bluetooth.vehicle.name));
      await tester.pumpAndSettle();
      expect(bluetooth.device, _Bluetooth.vehicle);
      expect(find.text('已开启 · ${_Bluetooth.vehicle.name}'), findsOneWidget);

      bluetooth.granted = false;
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.textContaining('允许 NoraMusic 访问附近设备'), findsOneWidget);
      await tester.tap(find.text('关闭自动播放'));
      await tester.pumpAndSettle();
      expect(bluetooth.device, isNull);
      expect(tester.takeException(), isNull);
    });
  }
}

class _Bluetooth extends CarBluetoothGateway {
  static const vehicle = CarBluetoothDevice(id: 'vehicle', name: '我的车机');
  CarBluetoothDevice? device;
  bool granted = true;

  @override
  Future<CarBluetoothDevice?> selectedDevice() async => device;

  @override
  Future<bool> requestPermission() async => granted;

  @override
  Future<List<CarBluetoothDevice>> pairedDevices() async => const [vehicle];

  @override
  Future<void> selectDevice(String? id) async {
    device = id == vehicle.id ? vehicle : null;
  }
}
