import 'bill_item.dart';

class Bill {
  final int? id;
  final String billNumber;
  final int? customerId;
  final String? customerName;
  final List<BillItem> items;
  final double discount;
  final String paymentMode;   // 'cash' | 'upi' | 'udhaar' | 'split'
  final double amountPaid;
  final String status;        // 'paid' | 'partial' | 'unpaid'
  final String? notes;
  final String? createdAt;

  Bill({
    this.id, required this.billNumber, this.customerId,
    this.customerName, required this.items,
    this.discount = 0, this.paymentMode = 'cash',
    required this.amountPaid, this.status = 'paid',
    this.notes, this.createdAt,
  });

  double get subtotal => items.fold(0, (s, i) => s + i.baseAmount);
  double get totalGst => items.fold(0, (s, i) => s + i.gstAmount);
  double get totalAmount => subtotal + totalGst - discount;
  double get amountDue => totalAmount - amountPaid;

  // GST breakdown for invoice
  Map<double, Map<String, double>> get gstBreakdown {
    final m = <double, Map<String, double>>{};
    for (final item in items) {
      if (item.gstRate == 0) continue;
      m[item.gstRate] ??= {'taxable': 0, 'cgst': 0, 'sgst': 0};
      m[item.gstRate]!['taxable'] = m[item.gstRate]!['taxable']! + item.baseAmount;
      m[item.gstRate]!['cgst'] = m[item.gstRate]!['cgst']! + item.gstAmount / 2;
      m[item.gstRate]!['sgst'] = m[item.gstRate]!['sgst']! + item.gstAmount / 2;
    }
    return m;
  }

  Map<String, dynamic> toMap() => {
    'bill_number': billNumber, 'customer_id': customerId,
    'customer_name': customerName, 'subtotal': subtotal,
    'total_gst': totalGst, 'discount': discount,
    'total_amount': totalAmount, 'payment_mode': paymentMode,
    'amount_paid': amountPaid, 'amount_due': amountDue,
    'status': status, 'notes': notes,
    'created_at': createdAt ?? DateTime.now().toIso8601String(),
  };
}