// ─── product.dart ───────────────────────────────────────────────────────────
class Product {
  final int? id;
  final String name;
  final String? hsnCode;
  final String? category;
  final String unit;
  final double sellingPrice;
  final double? purchasePrice;
  final double? mrp;
  final double gstRate;
  int stock;
  final int lowStockAlert;
  final String? barcode;
  final bool isActive;
  final String? createdAt;

  Product({
    this.id, required this.name, this.hsnCode, this.category,
    this.unit = 'piece', required this.sellingPrice,
    this.purchasePrice, this.mrp, this.gstRate = 0,
    this.stock = 0, this.lowStockAlert = 5,
    this.barcode, this.isActive = true, this.createdAt,
  });

  bool get isLowStock => stock > 0 && stock <= lowStockAlert;
  bool get isOutOfStock => stock <= 0;

  double get gstAmount => (sellingPrice * gstRate) / (100 + gstRate);
  double get basePrice => sellingPrice - gstAmount;

  Map<String, dynamic> toMap() => {
    'name': name, 'hsn_code': hsnCode, 'category': category,
    'unit': unit, 'selling_price': sellingPrice,
    'purchase_price': purchasePrice, 'mrp': mrp, 'gst_rate': gstRate,
    'stock': stock, 'low_stock_alert': lowStockAlert,
    'barcode': barcode, 'is_active': isActive ? 1 : 0,
    'created_at': createdAt ?? DateTime.now().toIso8601String(),
  };

  factory Product.fromMap(Map<String, dynamic> m) => Product(
    id: m['id'], name: m['name'], hsnCode: m['hsn_code'],
    category: m['category'], unit: m['unit'] ?? 'piece',
    sellingPrice: m['selling_price'], purchasePrice: m['purchase_price'],
    mrp: m['mrp'], gstRate: m['gst_rate'] ?? 0, stock: m['stock'] ?? 0,
    lowStockAlert: m['low_stock_alert'] ?? 5, barcode: m['barcode'],
    isActive: m['is_active'] == 1, createdAt: m['created_at'],
  );
}





