// ─── bill_item.dart ──────────────────────────────────────────────────────────
class BillItem {
  final int? id;
  final int? billId;
  final int productId;
  final String productName;
  final String? hsnCode;
  double quantity;
  final String? unit;
  final double sellingPrice;
  final double gstRate;

  BillItem({
    this.id, this.billId, required this.productId,
    required this.productName, this.hsnCode,
    required this.quantity, this.unit,
    required this.sellingPrice, this.gstRate = 0,
  });

  double get gstAmount => (sellingPrice * quantity * gstRate) / (100 + gstRate);
  double get total => sellingPrice * quantity;
  double get baseAmount => total - gstAmount;

  Map<String, dynamic> toMap() => {
    'bill_id': billId, 'product_id': productId,
    'product_name': productName, 'hsn_code': hsnCode,
    'quantity': quantity, 'unit': unit,
    'selling_price': sellingPrice, 'gst_rate': gstRate,
    'gst_amount': gstAmount, 'total': total,
  };

  factory BillItem.fromMap(Map<String, dynamic> m) => BillItem(
    id: m['id'], billId: m['bill_id'], productId: m['product_id'],
    productName: m['product_name'], hsnCode: m['hsn_code'],
    quantity: m['quantity'], unit: m['unit'],
    sellingPrice: m['selling_price'], gstRate: m['gst_rate'] ?? 0,
  );
}