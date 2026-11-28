import 'package:sqflite/sqflite.dart';

import '../../domain/entities/payment.dart';
import '../../domain/repositories/repositories.dart';

/// تنفيذ [PaymentRepository] فوق SQLite.
///
/// ملاحظة: لا يوجد أي `DELETE` هنا — الإلغاء عبر `markVoid` فقط (F-10).
class SqflitePaymentRepository implements PaymentRepository {
  @override
  Future<void> insert(DatabaseExecutor db, Payment payment) async {
    await db.insert('payments', payment.toMap());
  }

  @override
  Future<Payment?> getById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'payments',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Payment.fromMap(rows.first);
  }

  @override
  Future<Payment?> getByIdempotencyKey(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'payments',
      where: 'idempotency_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Payment.fromMap(rows.first);
  }

  @override
  Future<List<Payment>> paymentsForCustomer(
    DatabaseExecutor db,
    String customerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final rows = await db.query(
      'payments',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'occurred_at DESC, created_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(Payment.fromMap).toList();
  }

  @override
  Future<void> markVoid(
    DatabaseExecutor db,
    String id, {
    required String reason,
  }) async {
    await db.update(
      'payments',
      {'is_void': 1, 'void_reason': reason},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
