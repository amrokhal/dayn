/// أخطاء المجال الخاصة بـ DAYN — تُترجم إلى رسائل عربية في الواجهة
/// عبر [StringsAr] (المرحلة 3). لا تُعرض رسائل استثناءات تقنية للمستخدم.
library;

/// خطأ عام في DAYN.
class DaynException implements Exception {
  final String message;
  const DaynException(this.message);

  @override
  String toString() => 'DaynException: $message';
}

/// إدخال غير صالح (كمية ≤ 0، سعر سالب، فاتورة بلا أصناف، اسم زبون فارغ...).
class InvalidInputException extends DaynException {
  const InvalidInputException(super.message);
}

/// السجل المطلوب غير موجود.
class NotFoundException extends DaynException {
  const NotFoundException(super.message);
}

/// الزبون مؤرشف — لا يقبل فواتير أو دفعات جديدة (FR-02).
class CustomerArchivedException extends DaynException {
  const CustomerArchivedException(super.message);
}

/// الدفعة تتجاوز الرصيد المستحق (قاعدة F-04).
class InsufficientBalanceException extends DaynException {
  /// الرصيد المستحق الحالي بالقروش.
  final int currentBalancePiasters;

  const InsufficientBalanceException(
    super.message, {
    required this.currentBalancePiasters,
  });
}

/// عملية مكررة رُفضت (يُستخدم فقط عند فشل منطق عدم التكرار؛
/// في الحالة الطبيعية تعيد حالة الاستخدام السجل الموجود دون خطأ — F-07).
class DuplicateEntryException extends DaynException {
  const DuplicateEntryException(super.message);
}
