/// منتج في ذاكرة الاقتراحات (FR-06).
///
/// هذا الجدول **ذاكرة اقتراحات فقط وليس كتالوجًا إجباريًا**:
/// الفاتورة تحفظ نسخة من اسم المنتج وسعره وقت البيع في `invoice_items`،
/// فتغيير السعر هنا لا يغيّر الفواتير المحفوظة أبدًا.
/// الوحدة نص حر يكتبه صاحب الدكان (قرار المستخدم 2026-11-28).
class Product {
  final String id;
  final String name;
  final String defaultUnit;
  final int? lastUnitPricePiasters;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.name,
    this.defaultUnit = 'قطعة',
    this.lastUnitPricePiasters,
    required this.createdAt,
    required this.updatedAt,
  });

  Product copyWith({
    String? defaultUnit,
    int? lastUnitPricePiasters,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id,
      name: name,
      defaultUnit: defaultUnit ?? this.defaultUnit,
      lastUnitPricePiasters:
          lastUnitPricePiasters ?? this.lastUnitPricePiasters,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'default_unit': defaultUnit,
        'last_unit_price': lastUnitPricePiasters,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory Product.fromMap(Map<String, Object?> map) => Product(
        id: map['id'] as String,
        name: map['name'] as String,
        defaultUnit: map['default_unit'] as String? ?? 'قطعة',
        lastUnitPricePiasters: map['last_unit_price'] as int?,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );

  @override
  bool operator ==(Object other) => other is Product && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
