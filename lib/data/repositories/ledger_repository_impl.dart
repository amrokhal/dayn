import 'package:sqflite/sqflite.dart';

import '../../domain/entities/ledger_entry.dart';
import '../../domain/repositories/repositories.dart';

/// تنفيذ [LedgerRepository] فوق SQLite.
///
/// الرصيد يُحسب دائمًا من الدفتر — لا قيمة مخزنة (§3.2).
class SqfliteLedgerRepository implements LedgerRepository {
  @override
  Future<void> insert(DatabaseExecutor db, LedgerEntry entry) async {
    await db.insert('ledger_entries', entry.toMap());
  }

  @override
  Future<int> balance(DatabaseExecutor db, String customerId) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS balance '
      'FROM ledger_entries WHERE customer_id = ? AND is_void = 0',
      [customerId],
    );
    return rows.first['balance'] as int;
  }

  @override
  Future<List<LedgerEntry>> entriesForCustomer(
    DatabaseExecutor db,
    String customerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final rows = await db.query(
      'ledger_entries',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'occurred_at DESC, created_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(LedgerEntry.fromMap).toList();
  }

  @override
  Future<Map<String, int>> allBalances(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT customer_id, COALESCE(SUM(amount), 0) AS balance '
      'FROM ledger_entries WHERE is_void = 0 GROUP BY customer_id',
    );
    return {
      for (final row in rows)
        row['customer_id'] as String: row['balance'] as int,
    };
  }

  @override
  Future<List<RecentLedgerEntry>> recentEntries(
    DatabaseExecutor db, {
    int limit = 10,
  }) async {
    final rows = await db.rawQuery(
      'SELECT le.*, c.name AS customer_name '
      'FROM ledger_entries le '
      'JOIN customers c ON c.id = le.customer_id '
      'WHERE le.is_void = 0 '
      'ORDER BY le.occurred_at DESC, le.created_at DESC '
      'LIMIT ?',
      [limit],
    );
    return rows
        .map(
          (row) => RecentLedgerEntry(
            entry: LedgerEntry.fromMap(row),
            customerName: row['customer_name'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<PeriodSums> periodSums(
    DatabaseExecutor db, {
    required DateTime monthStart,
    required DateTime dayStart,
  }) async {
    final rows = await db.rawQuery(
      'SELECT '
      "COALESCE(SUM(CASE WHEN entry_type = 'purchase' AND occurred_at >= ? THEN amount ELSE 0 END), 0) AS month_purchases, "
      "COALESCE(SUM(CASE WHEN entry_type = 'payment' AND occurred_at >= ? THEN -amount ELSE 0 END), 0) AS month_payments, "
      "COALESCE(SUM(CASE WHEN entry_type = 'purchase' AND occurred_at >= ? THEN amount ELSE 0 END), 0) AS today_purchases, "
      "COALESCE(SUM(CASE WHEN entry_type = 'payment' AND occurred_at >= ? THEN -amount ELSE 0 END), 0) AS today_payments "
      'FROM ledger_entries WHERE is_void = 0',
      [
        monthStart.millisecondsSinceEpoch,
        monthStart.millisecondsSinceEpoch,
        dayStart.millisecondsSinceEpoch,
        dayStart.millisecondsSinceEpoch,
      ],
    );
    final row = rows.first;
    return PeriodSums(
      monthPurchasesPiasters: row['month_purchases'] as int,
      monthPaymentsPiasters: row['month_payments'] as int,
      todayPurchasesPiasters: row['today_purchases'] as int,
      todayPaymentsPiasters: row['today_payments'] as int,
    );
  }

  @override
  Future<LedgerEntry?> getBySource(
    DatabaseExecutor db,
    String sourceType,
    String sourceId,
  ) async {
    final rows = await db.query(
      'ledger_entries',
      where: 'source_type = ? AND source_id = ?',
      whereArgs: [sourceType, sourceId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LedgerEntry.fromMap(rows.first);
  }

  @override
  Future<int> totalOutstanding(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS total '
      'FROM ledger_entries WHERE is_void = 0',
    );
    return rows.first['total'] as int;
  }

  @override
  Future<int> totalPayments(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(-amount), 0) AS total '
      "FROM ledger_entries WHERE entry_type = 'payment' AND is_void = 0",
    );
    return rows.first['total'] as int;
  }

  @override
  Future<int> debtorCount(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM ('
      '  SELECT customer_id FROM ledger_entries '
      '  WHERE is_void = 0 GROUP BY customer_id HAVING SUM(amount) > 0'
      ')',
    );
    return (rows.first['n'] as int?) ?? 0;
  }
}
