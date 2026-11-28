import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../entities/ledger_entry.dart';
import '../entities/payment.dart';
import '../repositories/repositories.dart';
import 'base.dart';

/// حالة استخدام: إلغاء دفعة (FR-05 + F-05 + F-06).
///
/// مثل إلغاء الفاتورة تمامًا: لا حذف — تُعلَّم الدفعة ملغاة مع السبب،
/// ويُضاف قيد `reversal` بالمبلغ المعاكس (+المبلغ) مرتبط بالقيد الأصلي.
/// إلغاء دفعة ملغاة أصلًا يُرجعها دون تغيير.
class VoidPaymentUseCase extends DatabaseUseCase {
  final PaymentRepository payments;
  final LedgerRepository ledger;

  static const _uuid = Uuid();

  VoidPaymentUseCase({
    required super.dbFuture,
    required this.payments,
    required this.ledger,
  });

  Future<Payment> call(String paymentId, {required String reason}) async {
    if (reason.trim().isEmpty) {
      throw const InvalidInputException('سبب الإلغاء مطلوب');
    }
    return inTransaction((txn) async {
      final payment = await payments.getById(txn, paymentId);
      if (payment == null) {
        throw const NotFoundException('الدفعة غير موجودة');
      }
      if (payment.isVoid) {
        return payment;
      }

      await payments.markVoid(txn, paymentId, reason: reason.trim());

      final originalEntry =
          await ledger.getBySource(txn, 'payment', paymentId);
      final now = DateTime.now();
      await ledger.insert(
        txn,
        LedgerEntry(
          id: _uuid.v4(),
          customerId: payment.customerId,
          entryType: 'reversal',
          amountPiasters: payment.amountPiasters,
          sourceType: 'payment',
          sourceId: paymentId,
          relatedEntryId: originalEntry?.id,
          occurredAt: now,
          createdAt: now,
          note: reason.trim(),
        ),
      );

      return payment.copyWith(isVoid: true, voidReason: reason.trim());
    });
  }
}
