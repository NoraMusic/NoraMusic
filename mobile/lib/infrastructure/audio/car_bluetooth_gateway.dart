import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final carBluetoothGatewayProvider = Provider<CarBluetoothGateway>(
  (ref) => const CarBluetoothGateway(),
);

final selectedCarBluetoothDeviceProvider = FutureProvider<CarBluetoothDevice?>(
  (ref) => ref.watch(carBluetoothGatewayProvider).selectedDevice(),
);

class CarBluetoothDevice {
  const CarBluetoothDevice({required this.id, required this.name});

  factory CarBluetoothDevice.fromMap(Map<Object?, Object?> data) =>
      CarBluetoothDevice(
        id: data['id'] as String,
        name: data['name'] as String,
      );

  final String id;
  final String name;
}

class CarBluetoothGateway {
  const CarBluetoothGateway();

  static const _channel = MethodChannel('noramusic/car_bluetooth');

  Future<CarBluetoothDevice?> selectedDevice() async {
    final data = await _channel.invokeMapMethod<String, String>(
      'selectedDevice',
    );
    return data == null ? null : CarBluetoothDevice.fromMap(data);
  }

  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  Future<List<CarBluetoothDevice>> pairedDevices() async {
    final devices = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'pairedDevices',
    );
    return devices?.map(CarBluetoothDevice.fromMap).toList(growable: false) ??
        const [];
  }

  Future<void> selectDevice(String? id) =>
      _channel.invokeMethod<void>('selectDevice', id);
}
