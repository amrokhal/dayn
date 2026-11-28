import '../../core/quantity.dart';

/// فاتورة شراء (FR-04).
///
/// - `totalAmountPiasters` = مجموع `line_total` لأصنافها (قاعدة F-03).
/// - بعد الحفظ لا تعديل — التصحيح بقيد عكسي (قاعدة F-05).
/// - رقم الفاتورة متسلسل لكل الدكان (قاعدة F-08).
class Invoice {
  final String id;
  final String customerId;
  final int invoiceNumber;
  final int totalAmountPiasters;
  final DateTime occurredAt;
  final DateTime createdAt;
  final String? note;
  final bool isVoid;
  final String? voidReason;
  final String idempotencyKey;

  /// أصناف الفاتورة (تُملأ عند القراءة الكاملة، لا عند الإدخال).
  final List<InvoiceItem> items;

  const Invoice({
    required this.id,
    required this.customerId,
    required this.invoiceNumber,
    required this.totalAmountPiasters,
    required this.occurredAt,
    required this.createdAt,
    this.note,
    this.isVoid = false,
    this.voidReason,
    required this.idempotencyKey,
    this.items = const [],
  });

  Invoice copyWith({
    bool? isVoid,
    String? voidReason,
    List<InvoiceItem>? items,
  }) {
    return Invoice(
      id: id,
      customerId: customerId,
      invoiceNumber: invoiceNumber,
      totalAmountPiasters: totalAmountPiasters,
      occurredAt: occurredAt,
      createdAt: createdAt,
      note: note,
      isVoid: isVoid ?? this.isVoid,
      voidReason: voidReason ?? this.voidReason,
      idempotencyKey: idempotencyKey,
      items: items ?? this.items,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'customer_id': customerId,
        'invoice_number': invoiceNumber,
        'total_amount': totalAmountPiasters,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'note': note,
        'is_void': isVoid ? 1 : 0,
        'void_reason': voidReason,
        'idempotency_key': idempotencyKey,
      };

  factory Invoice.fromMap(Map<String, Object?> map) => Invoice(
        id: map['id'] as String,
        customerId: map['customer_id'] as String,
        invoiceNumber: map['invoice_number'] as int,
        totalAmountPiasters: map['total_amount'] as int,
        occurredAt:
            DateTime.fromMillisecondsSinceEpoch(map['occurred_at'] as int),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        note: map['note'] as String?,
        isVoid: (map['is_void'] as int) == 1,
        voidReason: map['void_reason'] as String?,
        idempotencyKey: map['idempotency_key'] as String,
      );

  @override
  bool operator ==(Object other) => other is Invoice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// صنف في فاتورة — لقطة تاريخية: الاسم والسعر وقت البيع لا يتغيران أبدًا.
class InvoiceItem {
  final String id;
  final String invoiceId;
  final String? productId;
  final String productName;

  /// الوحدة نص حر (كجم، علبة صلصة، رطل لبن...) — قرار المستخدم.
  final String unit;

  /// الكمية بالملي-وحدة (×1000).
  final int quantityMilli;

  /// سعر الوحدة بالقروش وقت البيع.
  final int unitPricePiasters;

  /// إجمالي السطر بالقروش = تقريب (quantity × price / 1000).
  final int lineTotalPiasters;
  final int sortOrder;

  const InvoiceItem({
    required this.id,
    required this.invoiceId,
    this.productId,
    required this.productName,
    required this.unit,
    required this.quantityMilli,
    required this.unitPricePiasters,
    required this.lineTotalPiasters,
    this.sortOrder = 0,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'invoice_id': invoiceId,
        'product_id': productId,
        'product_name': productName,
        'unit': unit,
        'quantity_milli': quantityMilli,
        'unit_price': unitPricePiasters,
        'line_total': lineTotalPiasters,
        'sort_order': sortOrder,
      };

  factory InvoiceItem.fromMap(Map<String, Object?> map) => InvoiceItem(
        id: map['id'] as String,
        invoiceId: map['invoice_id'] as String,
        productId: map['product_id'] as String?,
        productName: map['product_name'] as String,
        unit: map['unit'] as String,
        quantityMilli: map['quantity_milli'] as int,
        unitPricePiasters: map['unit_price'] as int,
        lineTotalPiasters: map['line_total'] as int,
        sortOrder: map['sort_order'] as int? ?? 0,
      );

  @override
  bool operator ==(Object other) =>
      other is InvoiceItem && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// مدخل صنف من الواجهة (قبل الحفظ) — الكمية تُمرَّر كنص عشري حر
/// مثل «1.5» وتُحوَّل إلى ملي-وحدة داخل حالة الاستخدام.
class InvoiceItemInput {
  /// اسم المنتج كما كتبه صاحب الدكان (نص حر).
  final String productName;

  /// الوحدة كما كتبها صاحب الدكان (نص حر، مثال: «علبة صلصة»).
  final String unit;

  /// الكمية كنص عشري («1.5») — تُحوَّل إلى ملي-وحدة.
  final String quantityText;

  /// سعر الوحدة بالقروش.
  final int unitPricePiasters;

  const InvoiceItemInput({
    required this.productName,
    required this.unit,
    required this.quantityText,
    required this.unitPricePiasters,
  });

  /// الكمية بالملي-وحدة (يرمي FormatException عند نص غير صالح).
  int get quantityMilli =>
      Quantity.fromDecimalString(quantityText).milli;

  /// إجمالي السطر بالقروش بقاعدة التقريب.
  int get lineTotalPiasters =>
      Quantity.lineTotalFor(quantityMilli, unitPricePiasters);
}
