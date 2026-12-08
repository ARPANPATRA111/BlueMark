import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

enum PermissionOutcome { granted, denied, permanentlyDenied, locationServicesOff }

/// Asks only for what each role actually needs, per Android version.
///
/// | Android | Student (advertise)                      | Teacher (scan)                         |
/// |---------|------------------------------------------|----------------------------------------|
/// | 12+     | BLUETOOTH_ADVERTISE, BLUETOOTH_CONNECT   | BLUETOOTH_SCAN (neverForLocation), CONNECT |
/// | ≤ 11    | nothing (install-time permissions)       | location + Location Services ON        |
///
/// iOS: CoreBluetooth shows its own prompt the first time BlueMark uses
/// Bluetooth, and the native bridge reports `unauthorized` if it is denied.
class PermissionService {
  Future<PermissionOutcome> ensureStudent({required int sdkInt}) async {
    if (!Platform.isAndroid || sdkInt < 31) {
      return PermissionOutcome.granted;
    }
    final outcome = await _request(<Permission>[Permission.bluetoothAdvertise, Permission.bluetoothConnect]);
    if (outcome == PermissionOutcome.granted && sdkInt >= 33) {
      // Only used for the "you're marked present" notice; never blocks check-in.
      await Permission.notification.request();
    }
    return outcome;
  }

  Future<PermissionOutcome> ensureTeacher({required int sdkInt}) async {
    if (!Platform.isAndroid) {
      return PermissionOutcome.granted;
    }
    if (sdkInt >= 31) {
      return _request(<Permission>[Permission.bluetoothScan, Permission.bluetoothConnect]);
    }
    final outcome = await _request(<Permission>[Permission.locationWhenInUse]);
    if (outcome != PermissionOutcome.granted) {
      return outcome;
    }
    final service = await Permission.locationWhenInUse.serviceStatus;
    return service == ServiceStatus.disabled ? PermissionOutcome.locationServicesOff : PermissionOutcome.granted;
  }

  Future<bool> openSettings() => openAppSettings();

  Future<PermissionOutcome> _request(List<Permission> permissions) async {
    final statuses = await permissions.request();
    var outcome = PermissionOutcome.granted;
    for (final permission in permissions) {
      final status = statuses[permission] ?? PermissionStatus.denied;
      if (status.isPermanentlyDenied) {
        return PermissionOutcome.permanentlyDenied;
      }
      if (!status.isGranted && !status.isLimited) {
        outcome = PermissionOutcome.denied;
      }
    }
    return outcome;
  }
}
