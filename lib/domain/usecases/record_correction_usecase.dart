import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../entities/ledger_entry.dart';
import '../repositories/repositories.dart';
import 'base.dart';

/// حالة استخدام: قيد تصحيح موثّق على رصيد زبون (F-05).
///
/// يُستخدم لتصحيح خطأ في الرصيد دون تعديل السجلات المحفوظة:
/// يُضاف قيد `correction` بالمبلغ الفرق (موجب لزيادة الدين، سالب لتخفيضه)
/// مع ملاحظة توضح السبب. القيد الأصلي لا يُمسّ أبدًا.
class RecordCorrectionUseCase extends DatabaseUseCase {
  final CustomerRepository customers;
  final LedgerRepository ledger;

  static const _uuid = Uuid();

  RecordCorrectionUseCase({
    required super.dbFuture,
    required this.customers,
    required this.ledger,
  });

  Future<LedgerEntry> call({
    required String customerId,
    required int amountPiasters,
    required String note,
    required DateTime occurredAt,
  }) async {
    if (amountPiasters == 0) {
      throw const InvalidInputException('مبلغ التصحيح لا يمكن أن يكون صفرًا');
    }
    if (note.trim().isEmpty) {
      throw const InvalidInputException('سبب التصحيح مطلوب');
    }
    return inTransaction((txn) async {
      final customer = await customers.getById(txn, customerId);
      if (customer == null) {
        throw const NotFoundException('الزبون غير موجود');
      }
      if (customer.isArchived) {
        throw const CustomerArchivedException(
          'الزبون مؤرشف ولا يقبل تصحيحات جديدة',
        );
      }
      final now = DateTime.now();
      final entry = LedgerEntry(
        id: _uuid.v4(),
        customerId: customerId,
        entryType: 'correction',
        amountPiasters: amountPiasters,
        sourceType: 'adjustment',
        occurredAt: occurredAt,
        createdAt: now,
        note: note.trim(),
      );
      await ledger.insert(txn, entry);
      return entry;
    });
  }
}
