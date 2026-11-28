import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../entities/ledger_entry.dart';
import '../entities/payment.dart';
import '../repositories/repositories.dart';
import 'base.dart';

/// مدخل تسجيل دفعة من الواجهة.
class RecordPaymentInput {
  final String customerId;

  /// المبلغ بالقروش (> 0).
  final int amountPiasters;
  final DateTime occurredAt;
  final String? note;

  /// مفتاح عدم تكرار — يُولَّد تلقائيًا إذا لم يُمرَّر (F-07).
  final String? idempotencyKey;

  const RecordPaymentInput({
    required this.customerId,
    required this.amountPiasters,
    required this.occurredAt,
    this.note,
    this.idempotencyKey,
  });
}

/// حالة استخدام: تسجيل دفعة (FR-05).
///
/// القواعد المطبَّقة:
/// - F-02: الدفعة + قيد الدفتر في معاملة واحدة.
/// - F-04: الدفعة ≤ الرصيد المستحق وقتها — تُقرأ داخل المعاملة نفسها.
/// - F-07: إعادة إرسال نفس مفتاح عدم التكرار تُرجع الدفعة الموجودة.
/// - الزبون المؤرشف لا يقبل دفعات جديدة (FR-02).
class RecordPaymentUseCase extends DatabaseUseCase {
  final CustomerRepository customers;
  final PaymentRepository payments;
  final LedgerRepository ledger;

  static const _uuid = Uuid();

  RecordPaymentUseCase({
    required super.dbFuture,
    required this.customers,
    required this.payments,
    required this.ledger,
  });

  Future<Payment> call(RecordPaymentInput input) async {
    if (input.amountPiasters <= 0) {
      throw const InvalidInputException('مبلغ الدفعة يجب أن يكون أكبر من صفر');
    }
    final idempotencyKey = input.idempotencyKey ?? _uuid.v4();

    return inTransaction((txn) async {
      final customer = await customers.getById(txn, input.customerId);
      if (customer == null) {
        throw const NotFoundException('الزبون غير موجود');
      }
      if (customer.isArchived) {
        throw const CustomerArchivedException(
          'الزبون مؤرشف ولا يقبل دفعات جديدة',
        );
      }

      // عدم التكرار: إعادة نفس المفتاح تُرجع الدفعة الموجودة (F-07).
      final existing =
          await payments.getByIdempotencyKey(txn, idempotencyKey);
      if (existing != null) {
        return existing;
      }

      // التحقق من الرصيد داخل المعاملة نفسها (F-04).
      final balance = await ledger.balance(txn, input.customerId);
      if (input.amountPiasters > balance) {
        throw InsufficientBalanceException(
          'المبلغ أكبر من الدين المستحق على الزبون',
          currentBalancePiasters: balance,
        );
      }

      final now = DateTime.now();
      final paymentId = _uuid.v4();
      final payment = Payment(
        id: paymentId,
        customerId: input.customerId,
        amountPiasters: input.amountPiasters,
        occurredAt: input.occurredAt,
        createdAt: now,
        note: input.note?.trim().isEmpty == true ? null : input.note?.trim(),
        idempotencyKey: idempotencyKey,
      );
      await payments.insert(txn, payment);

      // قيد الدفتر: تخفيض الدين بمبلغ الدفعة (F-02).
      await ledger.insert(
        txn,
        LedgerEntry(
          id: _uuid.v4(),
          customerId: input.customerId,
          entryType: 'payment',
          amountPiasters: -input.amountPiasters,
          sourceType: 'payment',
          sourceId: paymentId,
          occurredAt: input.occurredAt,
          createdAt: now,
          note: input.note?.trim().isEmpty == true ? null : input.note?.trim(),
        ),
      );

      return payment;
    });
  }
}
