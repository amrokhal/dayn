import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../entities/invoice.dart';
import '../entities/ledger_entry.dart';
import '../repositories/repositories.dart';
import 'base.dart';

/// حالة استخدام: إلغاء فاتورة (FR-04 + F-05 + F-06).
///
/// الإلغاء **لا يحذف** الفاتورة ولا أصنافها ولا قيدها الأصلي:
/// - تُعلَّم الفاتورة `is_void = 1` مع سبب الإلغاء.
/// - يُضاف قيد `reversal` بالمبلغ المعاكس مرتبط بالقيد الأصلي.
/// - القيد الأصلي يبقى غير ملغى حتى لا يُخصم المبلغ مرتين من الرصيد
///   (تصحيح موثّق لصياغة F-06 في تحليل المرحلة الأولى — انظر تعليق
///   [LedgerEntry] والملاحظات في `phase-2-notes.md`).
/// - العملية مكررة بأمان: إلغاء فاتورة ملغاة أصلًا يُرجعها دون تغيير.
class VoidInvoiceUseCase extends DatabaseUseCase {
  final InvoiceRepository invoices;
  final LedgerRepository ledger;

  static const _uuid = Uuid();

  VoidInvoiceUseCase({
    required super.dbFuture,
    required this.invoices,
    required this.ledger,
  });

  Future<Invoice> call(String invoiceId, {required String reason}) async {
    if (reason.trim().isEmpty) {
      throw const InvalidInputException('سبب الإلغاء مطلوب');
    }
    return inTransaction((txn) async {
      final invoice = await invoices.getById(txn, invoiceId);
      if (invoice == null) {
        throw const NotFoundException('الفاتورة غير موجودة');
      }
      if (invoice.isVoid) {
        return invoice;
      }

      await invoices.markVoid(txn, invoiceId, reason: reason.trim());

      final originalEntry =
          await ledger.getBySource(txn, 'invoice', invoiceId);
      final now = DateTime.now();
      await ledger.insert(
        txn,
        LedgerEntry(
          id: _uuid.v4(),
          customerId: invoice.customerId,
          entryType: 'reversal',
          amountPiasters: -invoice.totalAmountPiasters,
          sourceType: 'invoice',
          sourceId: invoiceId,
          relatedEntryId: originalEntry?.id,
          occurredAt: now,
          createdAt: now,
          note: reason.trim(),
        ),
      );

      return invoice.copyWith(isVoid: true, voidReason: reason.trim());
    });
  }
}
