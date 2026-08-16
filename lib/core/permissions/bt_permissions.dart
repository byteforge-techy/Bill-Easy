// ─────────────────────────────────────────────────────────────────────────────
// lib/core/permissions/bt_permissions.dart
//
// print_bluetooth_thermal does NOT request runtime Bluetooth permissions on
// Android 12+ (it expects the app to do it). Call ensureBluetoothPermissions()
// before listing/connecting printers, otherwise the call silently fails and the
// user has to enable Bluetooth permission manually in Settings.
//
// Requires: flutter pub add permission_handler
// And these in AndroidManifest.xml (above <application>):
//   <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
//   <uses-permission android:name="android.permission.BLUETOOTH_SCAN"
//       android:usesPermissionFlags="neverForLocation"/>
//   <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
//   <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

class BtPermissionResult {
  final bool granted;
  final bool permanentlyDenied; // user ticked "Don't ask again" → must use Settings
  const BtPermissionResult(this.granted, this.permanentlyDenied);
}

/// Requests the Bluetooth permissions needed to scan/connect a thermal printer.
/// On Android < 12 these are install-time and resolve as granted automatically.
Future<BtPermissionResult> ensureBluetoothPermissions() async {
  if (!Platform.isAndroid) return const BtPermissionResult(true, false);

  final statuses = await [
    Permission.bluetoothConnect,
    Permission.bluetoothScan,
  ].request();

  final granted = statuses.values.every((s) => s.isGranted);
  final permanentlyDenied =
  statuses.values.any((s) => s.isPermanentlyDenied);

  return BtPermissionResult(granted, permanentlyDenied);
}

/// Opens the app's system settings page (for the permanently-denied case).
Future<void> openBluetoothSettings() => openAppSettings();