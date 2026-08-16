// ─────────────────────────────────────────────────────────────────────────────
// lib/features/billing/widgets/qty_input_dialog.dart
//
// Loose-weight + countable quantity entry for the billing cart.
//   • Weighed units (kg, g, litre, ml) → a tappable pill that opens a numeric
//     dialog; for kg/litre it offers quick chips (250 g, 500 g, 1 kg …).
//   • Countable units (piece, box, dozen, pack) → the familiar +/- steppers,
//     and the number is tappable to type a big count directly.
// Both call onQtyChange(newQty), which your _updateQty already stock-clamps.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';

const _brand = Color(0xFF185FA5);
const _weighedUnits = {'kg', 'g', 'litre', 'ml'};

bool isWeighed(String unit) => _weighedUnits.contains(unit.toLowerCase());

String _fmtQty(double q) =>
    q % 1 == 0 ? q.toInt().toString() : q.toString();

/// Numeric quantity entry. Returns the new quantity, or null if cancelled.
Future<double?> showQtyDialog(
    BuildContext context, {
      required double current,
      required String unit,
      required double maxStock,
    }) {
  final ctrl = TextEditingController(text: _fmtQty(current));
  final u = unit.toLowerCase();

  // Quick chips for the common loose-goods fractions (stored in the base unit).
  final chips = <MapEntry<String, double>>[
    if (u == 'kg') ...[
      const MapEntry('250 g', 0.25),
      const MapEntry('500 g', 0.5),
      const MapEntry('750 g', 0.75),
      const MapEntry('1 kg', 1.0),
    ],
    if (u == 'litre') ...[
      const MapEntry('250 ml', 0.25),
      const MapEntry('500 ml', 0.5),
      const MapEntry('1 L', 1.0),
    ],
  ];

  return showDialog<double>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(builder: (dialogCtx, setS) {
        void setVal(double v) {
          ctrl.text = _fmtQty(v);
          setS(() {});
        }

        return AlertDialog(
          title: Text('Quantity ($unit)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  suffixText: unit,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: chips
                      .map((c) => ActionChip(
                    label: Text(c.key),
                    onPressed: () => setVal(c.value),
                  ))
                      .toList(),
                ),
              ],
              if (maxStock < 9999) ...[
                const SizedBox(height: 8),
                Text('In stock: ${_fmtQty(maxStock)} $unit',
                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _brand),
              onPressed: () {
                final v = double.tryParse(ctrl.text.trim());
                if (v == null || v <= 0) {
                  Navigator.pop(dialogCtx); // 0/invalid → cancel
                  return;
                }
                Navigator.pop(dialogCtx, v);
              },
              child: const Text('Set'),
            ),
          ],
        );
      });
    },
  );
}

/// Cart quantity control: pill for weighed goods, steppers for countable.
class QtyControl extends StatelessWidget {
  final Map<String, dynamic> item;
  final ValueChanged<double> onQtyChange;
  const QtyControl({super.key, required this.item, required this.onQtyChange});

  @override
  Widget build(BuildContext context) {
    final qty = (item['qty'] as num).toDouble();
    final unit = (item['unit'] ?? 'piece').toString();
    final maxStock = (item['max_stock'] as num?)?.toDouble() ?? 9999;

    Future<void> edit() async {
      final q = await showQtyDialog(context,
          current: qty, unit: unit, maxStock: maxStock);
      if (q != null) onQtyChange(q);
    }

    if (isWeighed(unit)) {
      return GestureDetector(
        onTap: edit,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFE6F1FB),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${_fmtQty(qty)} $unit',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: _brand)),
              const SizedBox(width: 4),
              const Icon(Icons.edit, size: 13, color: _brand),
            ],
          ),
        ),
      );
    }

    // Countable
    return Row(
      children: [
        GestureDetector(
          onTap: () => onQtyChange(qty - 1),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(Icons.remove, size: 16),
          ),
        ),
        GestureDetector(
          onTap: edit,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(_fmtQty(qty),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        GestureDetector(
          onTap: () => onQtyChange(qty + 1),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _brand,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(Icons.add, size: 16, color: Colors.white),
          ),
        ),
      ],
    );
  }
}