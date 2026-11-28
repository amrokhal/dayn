/// قيد في دفتر القيود — مصدر الحقيقة الوحيد للأرصدة (§3.2).
///
/// الإشارة: موجب = زيادة الدين (شراء)، سالب = تخفيض الدين (دفعة / عكس).
///
/// الرصيد يُحسب دائمًا:
/// `SELECT COALESCE(SUM(amount), 0) FROM ledger_entries
///  WHERE customer_id = ? AND is_void = 0`
///
/// ملاحظة تصحيحية مهمة (انحراف موثّق عن §3.3 F-06):
/// عند إلغاء فاتورة/دفعة يُضاف قيد `reversal` بالمبلغ المعاكس ويبقى القيد
/// الأصلي **غير ملغى** (`is_void = 0`)، لأن إلغاء الأصلي مع إضافة العكس
/// كان سيخصم المبلغ مرتين من الرصيد. القيد الأصلي يُعرف أنه ملغى من
/// `is_void = 1` على الفاتورة/الدفعة نفسها ومن `related_entry_id` على قيد العكس.
class LedgerEntry {
  final String id;
  final String customerId;

  /// 'purchase' | 'payment' | 'correction' | 'reversal'
  final String entryType;

  /// بالقروش؛ موجب للشراء، سالب للدفعة/العكس. لا يكون صفرًا أبدًا.
  final int amountPiasters;

  /// 'invoice' | 'payment' | 'adjustment'
  final String sourceType;
  final String? sourceId;

  /// للقيد العكسي: معرّف القيد الأصلي.
  final String? relatedEntryId;
  final DateTime occurredAt;
  final DateTime createdAt;
  final String? note;
  final bool isVoid;

  const LedgerEntry({
    required this.id,
    required this.customerId,
    required this.entryType,
    required this.amountPiasters,
    required this.sourceType,
    this.sourceId,
    this.relatedEntryId,
    required this.occurredAt,
    required this.createdAt,
    this.note,
    this.isVoid = false,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'customer_id': customerId,
        'entry_type': entryType,
        'amount': amountPiasters,
        'source_type': sourceType,
        'source_id': sourceId,
        'related_entry_id': relatedEntryId,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'note': note,
        'is_void': isVoid ? 1 : 0,
      };

  factory LedgerEntry.fromMap(Map<String, Object?> map) => LedgerEntry(
        id: map['id'] as String,
        customerId: map['customer_id'] as String,
        entryType: map['entry_type'] as String,
        amountPiasters: map['amount'] as int,
        sourceType: map['source_type'] as String,
        sourceId: map['source_id'] as String?,
        relatedEntryId: map['related_entry_id'] as String?,
        occurredAt:
            DateTime.fromMillisecondsSinceEpoch(map['occurred_at'] as int),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        note: map['note'] as String?,
        isVoid: (map['is_void'] as int) == 1,
      );

  @override
  bool operator ==(Object other) =>
      other is LedgerEntry && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// قيد دفتر مع اسم صاحبه — نتيجة استعلام مجمّع واحد للوحة التحكم
/// (المرحلة 9: بدل استعلام لكل زبون).
class RecentLedgerEntry {
  final LedgerEntry entry;
  final String customerName;

  const RecentLedgerEntry({
    required this.entry,
    required this.customerName,
  });
}

/// مجاميع فترة من دفتر القيود — استعلام تجميعي واحد (المرحلة 9).
class PeriodSums {
  final int monthPurchasesPiasters;
  final int monthPaymentsPiasters;
  final int todayPurchasesPiasters;
  final int todayPaymentsPiasters;

  const PeriodSums({
    required this.monthPurchasesPiasters,
    required this.monthPaymentsPiasters,
    required this.todayPurchasesPiasters,
    required this.todayPaymentsPiasters,
  });
}
