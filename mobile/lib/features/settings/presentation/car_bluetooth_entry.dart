import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/infrastructure/audio/car_bluetooth_gateway.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class CarBluetoothEntry extends ConsumerStatefulWidget {
  const CarBluetoothEntry({super.key});

  @override
  ConsumerState<CarBluetoothEntry> createState() => _CarBluetoothEntryState();
}

class _CarBluetoothEntryState extends ConsumerState<CarBluetoothEntry> {
  bool _opening = false;

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedCarBluetoothDeviceProvider);
    return EntryRow(
      inGroup: true,
      icon: Icons.directions_car_outlined,
      title: '车载蓝牙自动播放',
      subtitle: selected.when(
        data: (device) =>
            device == null ? '关闭 · 选择已配对的车机' : '已开启 · ${device.name}',
        error: (_, _) => '读取设置失败',
        loading: () => '读取设置中…',
      ),
      onTap: _opening || selected.isLoading
          ? null
          : () => _choose(selected.value),
    );
  }

  Future<void> _choose(CarBluetoothDevice? current) async {
    final gateway = ref.read(carBluetoothGatewayProvider);
    setState(() => _opening = true);
    try {
      List<CarBluetoothDevice> devices = const [];
      String? message;
      try {
        if (await gateway.requestPermission()) {
          devices = await gateway.pairedDevices();
          if (devices.isEmpty) message = '请先在手机蓝牙设置中配对车机。';
        } else {
          message = '请在系统设置中允许 NoraMusic 访问附近设备。';
        }
      } on PlatformException catch (error) {
        message = error.message ?? '暂时无法读取已配对的设备。';
      }
      if (!mounted) return;
      final choice = await showNoraSheet<String>(
        context,
        title: '车载蓝牙自动播放',
        child: _DeviceChoices(
          devices: devices,
          selectedId: current?.id,
          message: message,
        ),
      );
      if (!mounted || choice == null) return;
      await gateway.selectDevice(choice.isEmpty ? null : choice);
      if (mounted) ref.invalidate(selectedCarBluetoothDeviceProvider);
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? '车机设置保存失败，请重试。')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }
}

class _DeviceChoices extends StatelessWidget {
  const _DeviceChoices({
    required this.devices,
    required this.selectedId,
    required this.message,
  });

  final List<CarBluetoothDevice> devices;
  final String? selectedId;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final titleStyle = tokens.typo.bodyStrong.copyWith(
      color: tokens.colors.textPrimary,
    );

    Widget choice(String id, String title, bool selected) => Semantics(
      selected: selected,
      child: ListTile(
        key: ValueKey(id),
        titleTextStyle: titleStyle,
        iconColor: tokens.colors.accent,
        title: Text(title),
        trailing: selected ? const Icon(Icons.check_rounded) : null,
        onTap: () => Navigator.of(context, rootNavigator: true).pop(id),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null)
          Padding(
            padding: tokens.space.contentPadding,
            child: Text(
              message!,
              style: tokens.typo.body.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
        choice('', '关闭自动播放', selectedId == null),
        for (final device in devices)
          choice(device.id, device.name, device.id == selectedId),
      ],
    );
  }
}
