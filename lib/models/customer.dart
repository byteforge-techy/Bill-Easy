// ─── customer.dart ───────────────────────────────────────────────────────────
class Customer {
  final int? id;
  final String name;
  final String? mobile;
  final String? address;
  final String? gstin;
  double totalDue;
  final String? createdAt;

  Customer({
    this.id, required this.name, this.mobile, this.address,
    this.gstin, this.totalDue = 0, this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'name': name, 'mobile': mobile, 'address': address,
    'gstin': gstin, 'total_due': totalDue,
    'created_at': createdAt ?? DateTime.now().toIso8601String(),
  };

  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
    id: m['id'], name: m['name'], mobile: m['mobile'],
    address: m['address'], gstin: m['gstin'],
    totalDue: m['total_due'] ?? 0, createdAt: m['created_at'],
  );
}