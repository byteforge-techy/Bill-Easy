// ─────────────────────────────────────────────────────────────────────────────
// lib/features/settings/screens/printer_settings_screen.dart
//
// Lets the shopkeeper pick which paired Bluetooth printer to use, saves the
// choice, and runs a test print. Reachable from Profile/Settings, and the
// bill-success screen falls back to it when no printer is selected.
//
// FIX: Bluetooth permission is now requested FIRST in _load(), BEFORE any call
// into PrintBluetoothThermal. Previously _load() called isBluetoothOn first;
// on Android 12+ bluetoothEnabled returns false without BLUETOOTH_CONNECT, so
// _load() hit the "Bluetooth is off" early-return and never reached the
// permission request inside pairedPrinters() — which is why no dialog ever
// appeared and nothing logged until the permission was granted by hand.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import '../../../core/printing/thermal_printer_service.dart';
import '../../../core/permissions/bt_permissions.dart';

class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  final _svc = ThermalPrinterService.instance;
  List<PrinterDevice> _devices = [];
  String? _selectedMac;
  bool _loading = true;
  bool _btOff = false;
  bool _permDenied = false;          // permission not granted (can re-ask)
  bool _permPermanentlyDenied = false; // "Don't ask again" → must open Settings

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);

    // 1) PERMISSION FIRST — must run before any PrintBluetoothThermal call,
    //    otherwise bluetoothEnabled/pairedBluetooths fail silently on Android 12+.
    final perm = await ensureBluetoothPermissions();
    debugPrint('BT granted=${perm.granted} '
        'permanentlyDenied=${perm.permanentlyDenied}');
    if (!perm.granted) {
      setState(() {
        _permDenied = true;
        _permPermanentlyDenied = perm.permanentlyDenied;
        _btOff = false;
        _loading = false;
      });
      return;
    }

    // 2) Now it's safe to read the adapter state.
    final on = await _svc.isBluetoothOn;
    if (!on) {
      setState(() {
        _btOff = true;
        _permDenied = false;
        _loading = false;
      });
      return;
    }

    // 3) List paired printers.
    final devices = await _svc.pairedPrinters();
    final saved = await _svc.savedPrinter();
    setState(() {
      _devices = devices;
      _selectedMac = saved?.mac;
      _btOff = false;
      _permDenied = false;
      _permPermanentlyDenied = false;
      _loading = false;
    });
  }

  Future<void> _select(PrinterDevice d) async {
    await _svc.savePrinter(d);
    setState(() => _selectedMac = d.mac);
    _snack('${d.name} set as your printer');
  }

  Future<void> _testPrint() async {
    _snack('Printing test receipt…');
    final demo = <String, dynamic>{
      'bill_number': 'TEST-001',
      'customer_name': 'Test Customer',
      'subtotal': 100.0,
      'total_gst': 0.0,
      'discount': 0.0,
      'total_amount': 100.0,
      'amount_paid': 100.0,
      'amount_due': 0.0,
      'payment_mode': 'cash',
      'created_at': DateTime.now().toIso8601String(),
      'items': [
        {'name': 'Sample item', 'qty': 2, 'selling_price': 50, 'total': 100},
      ],
    };
    final err = await _svc.printBill(demo);
    _snack(err ?? 'Test receipt printed ✓');
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Printer'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _permDenied
          ? _permissionMessage()
          : _btOff
          ? _message(
        Icons.bluetooth_disabled,
        'Bluetooth is off',
        'Turn on Bluetooth, then tap refresh.',
      )
          : _devices.isEmpty
          ? _message(
        Icons.print_disabled,
        'No paired printers',
        'Pair your 58mm thermal printer in Android\n'
            'Settings → Bluetooth first, then tap refresh.',
      )
          : ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text('Tap a printer to use it for bills',
                style: TextStyle(color: Colors.grey)),
          ),
          ..._devices.map((d) {
            final selected = d.mac == _selectedMac;
            return Card(
              child: ListTile(
                leading: Icon(Icons.print,
                    color: selected
                        ? const Color(0xFF185FA5)
                        : Colors.grey),
                title: Text(d.name),
                subtitle: Text(d.mac),
                trailing: selected
                    ? const Icon(Icons.check_circle,
                    color: Color(0xFF1D9E75))
                    : null,
                onTap: () => _select(d),
              ),
            );
          }),
          const SizedBox(height: 16),
          if (_selectedMac != null)
            FilledButton.icon(
              onPressed: _testPrint,
              icon: const Icon(Icons.receipt_long),
              label: const Text('Print test receipt'),
            ),
        ],
      ),
    );
  }

  // Shown when BLUETOOTH_CONNECT/SCAN ("Nearby devices") isn't granted.
  Widget _permissionMessage() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bluetooth_disabled, size: 56, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('Allow Nearby devices',
              style:
              TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(
            _permPermanentlyDenied
                ? 'Bluetooth permission is blocked. Open Settings →\n'
                'Permissions → Nearby devices and allow it, then return.'
                : 'BillEasy needs the Nearby devices permission to find\n'
                'and print to your Bluetooth printer.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 20),
          if (_permPermanentlyDenied)
            FilledButton.icon(
              onPressed: () async {
                await openBluetoothSettings();
                // Re-check when they come back.
                if (mounted) _load();
              },
              icon: const Icon(Icons.settings),
              label: const Text('Open settings'),
            )
          else
            FilledButton.icon(
              onPressed: _load, // re-requests the permission
              icon: const Icon(Icons.bluetooth),
              label: const Text('Allow'),
            ),
        ],
      ),
    ),
  );

  Widget _message(IconData icon, String title, String body) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: Colors.grey),
          const SizedBox(height: 16),
          Text(title,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(body,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey)),
        ],
      ),
    ),
  );
}