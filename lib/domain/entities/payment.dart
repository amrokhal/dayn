/// دفعة (FR-05).
///
/// - المبلغ بالقروش، > 0.
/// - لا تتجاوز الرصيد المستحق وقتها (قاعدة F-04).
/// - بعد الحفظ لا تعديل — التصحيح بقيد عكسي (قاعدة F-05).
class Payment {
  final String id;
  final String customerId;
  final int amountPiasters;
  final DateTime occurredAt;
  final DateTime createdAt;
  final String? note;
  final bool isVoid;
  final String? voidReason;
  final String idempotencyKey;

  const Payment({
    required this.id,
    required this.customerId,
    required this.amountPiasters,
    required this.occurredAt,
    required this.createdAt,
    this.note,
    this.isVoid = false,
    this.voidReason,
    required this.idempotencyKey,
  });

  Payment copyWith({bool? isVoid, String? voidReason}) {
    return Payment(
      id: id,
      customerId: customerId,
      amountPiasters: amountPiasters,
      occurredAt: occurredAt,
      createdAt: createdAt,
      note: note,
      isVoid: isVoid ?? this.isVoid,
      voidReason: voidReason ?? this.voidReason,
      idempotencyKey: idempotencyKey,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'customer_id': customerId,
        'amount': amountPiasters,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'note': note,
        'is_void': isVoid ? 1 : 0,
        'void_reason': voidReason,
        'idempotency_key': idempotencyKey,
      };

  factory Payment.fromMap(Map<String, Object?> map) => Payment(
        id: map['id'] as String,
        customerId: map['customer_id'] as String,
        amountPiasters: map['amount'] as int,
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
  bool operator ==(Object other) => other is Payment && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
