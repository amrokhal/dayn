import 'package:sqflite/sqflite.dart';

import '../../domain/repositories/repositories.dart';

/// تنفيذ [SettingsRepository] فوق SQLite.
///
/// العملة الجنيه السوداني فقط في الإصدار 1 (قرار المستخدم 2026-11-28).
/// لا يوجد مفتاح لاسم الدكان ولا لـ PIN.
class SqfliteSettingsRepository implements SettingsRepository {
  @override
  Future<String?> get(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  @override
  Future<void> set(DatabaseExecutor db, String key, String value) async {
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<String> currency(DatabaseExecutor db) async {
    return await get(db, 'currency') ?? 'SDG';
  }

  @override
  Future<int> nextInvoiceNumber(DatabaseExecutor db) async {
    final current = int.tryParse(await get(db, 'invoice_counter') ?? '0') ?? 0;
    final next = current + 1;
    await set(db, 'invoice_counter', next.toString());
    return next;
  }
}
