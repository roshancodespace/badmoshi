import 'dart:async';
import 'package:flutter/services.dart';

enum HidConnectionState {
  bluetoothOff,
  missingPermissions,
  unregistered,
  disconnected,
  connecting,
  connected,
}

class HidStatus {
  final HidConnectionState state;
  final String? deviceName;
  final String? deviceAddress;
  final String? adapterName;
  final String spoofedName;
  final bool bluetoothEnabled;
  final bool hasBtPermissions;
  final bool hasNotificationPermission;
  final bool batteryExempt;
  final bool capsLockOn;

  const HidStatus({
    this.state = HidConnectionState.unregistered,
    this.deviceName,
    this.deviceAddress,
    this.adapterName,
    this.spoofedName = 'Koder',
    this.bluetoothEnabled = false,
    this.hasBtPermissions = false,
    this.hasNotificationPermission = true,
    this.batteryExempt = false,
    this.capsLockOn = false,
  });

  bool get isConnected => state == HidConnectionState.connected;

  static HidStatus fromMap(Map<Object?, Object?> map) {
    final rawState = map['state'] as String? ?? 'unregistered';
    final state = HidConnectionState.values.firstWhere(
      (e) => e.name == rawState,
      orElse: () => HidConnectionState.unregistered,
    );
    return HidStatus(
      state: state,
      deviceName: map['deviceName'] as String?,
      deviceAddress: map['deviceAddress'] as String?,
      adapterName: map['adapterName'] as String?,
      spoofedName: map['spoofedName'] as String? ?? 'Koder',
      bluetoothEnabled: map['bluetoothEnabled'] as bool? ?? false,
      hasBtPermissions: map['hasBtPermissions'] as bool? ?? false,
      hasNotificationPermission: map['hasNotificationPermission'] as bool? ?? true,
      batteryExempt: map['batteryExempt'] as bool? ?? false,
      capsLockOn: map['capsLockOn'] as bool? ?? false,
    );
  }
}

class BondedDevice {
  final String name;
  final String address;
  final int majorClass;

  const BondedDevice({
    required this.name,
    required this.address,
    required this.majorClass,
  });

  static BondedDevice fromMap(Map<Object?, Object?> map) => BondedDevice(
        name: map['name'] as String? ?? 'Unknown',
        address: map['address'] as String? ?? '',
        majorClass: map['majorClass'] as int? ?? 0,
      );
}

class HidBridge {
  static const _method = MethodChannel('remote_coder/hid');
  static const _events = EventChannel('remote_coder/hid_events');

  Stream<HidStatus>? _statusStream;

  Stream<HidStatus> get statusStream {
    _statusStream ??= _events
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => HidStatus.fromMap(e as Map<Object?, Object?>));
    return _statusStream!;
  }

  Future<HidStatus> getStatus() async {
    final map = await _method.invokeMapMethod<Object?, Object?>('getStatus');
    return map == null ? const HidStatus() : HidStatus.fromMap(map);
  }

  Future<void> requestPermissions() => _method.invokeMethod<void>('requestPermissions');
  Future<void> requestNotificationPermission() =>
      _method.invokeMethod<void>('requestNotificationPermission');
  Future<void> requestEnableBluetooth() => _method.invokeMethod<void>('requestEnableBluetooth');
  Future<void> requestDiscoverable({int seconds = 120}) =>
      _method.invokeMethod<void>('requestDiscoverable', {'seconds': seconds});
  Future<void> openAppSettings() => _method.invokeMethod<void>('openAppSettings');
  Future<void> openBluetoothSettings() =>
      _method.invokeMethod<void>('openBluetoothSettings');
  Future<void> requestBatteryOptimizationExemption() =>
      _method.invokeMethod<void>('requestBatteryOptimizationExemption');

  Future<void> registerHid(String spoofedName) =>
      _method.invokeMethod<void>('registerHid', {'spoofedName': spoofedName});

  Future<void> setSpoofedName(String name) =>
      _method.invokeMethod<void>('setSpoofedName', {'name': name});

  Future<List<BondedDevice>> getBondedDevices() async {
    final raw = await _method.invokeListMethod<Object?>('getBondedDevices');
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(BondedDevice.fromMap)
        .toList();
  }

  Future<bool> connect(String address) async =>
      await _method.invokeMethod<bool>('connect', {'address': address}) ?? false;

  Future<void> disconnect() => _method.invokeMethod<void>('disconnect');

  Future<bool> unpair(String address) async =>
      await _method.invokeMethod<bool>('unpair', {'address': address}) ?? false;

  Future<bool> sendKeyTap(int usage, {int modifiers = 0, int dwellMs = 8}) async =>
      await _method.invokeMethod<bool>('sendKeyTap', {
        'usage': usage,
        'modifiers': modifiers,
        'dwellMs': dwellMs,
      }) ??
      false;

  Future<void> startKeepAlive({
    required String title,
    required String body,
    int progress = -1,
    int max = 0,
    bool indeterminate = false,
  }) =>
      _method.invokeMethod<void>('startKeepAlive', {
        'title': title,
        'body': body,
        'progress': progress,
        'max': max,
        'indeterminate': indeterminate,
      });

  Future<void> updateKeepAlive({
    required String title,
    required String body,
    int progress = -1,
    int max = 0,
    bool indeterminate = false,
  }) =>
      _method.invokeMethod<void>('updateKeepAlive', {
        'title': title,
        'body': body,
        'progress': progress,
        'max': max,
        'indeterminate': indeterminate,
      });

  Future<void> stopKeepAlive() => _method.invokeMethod<void>('stopKeepAlive');

  Future<void> playAlertSound() => _method.invokeMethod<void>('playAlertSound');
}

