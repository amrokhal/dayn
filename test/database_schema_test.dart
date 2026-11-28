import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/core/database/schema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('كل الجداول الثمانية موجودة', () async {
    for (final table in Schema.tableNames) {
      final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        [table],
      );
      expect(rows, isNotEmpty, reason: 'الجدول $table غير موجود');
    }
  });

  test('القيم الافتراضية عند الإنشاء', () async {
    final currency = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['currency'],
    );
    expect(currency.first['value'], 'SDG');
    final language = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['language'],
    );
    expect(language.first['value'], 'ar');
    final counter = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['invoice_counter'],
    );
    expect(counter.first['value'], '0');
    // لا يوجد مفتاح لاسم الدكان ولا لـ PIN (قرار المستخدم).
    final shopName = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['shop_name'],
    );
    expect(shopName, isEmpty);
    final pin = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['pin_enabled'],
    );
    expect(pin, isEmpty);
  });

  test('قيود CHECK: مبلغ صفر في الدفتر مرفوض', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('customers', {
      'id': 'c1',
      'name': 'زبون تجريبي',
      'created_at': now,
      'updated_at': now,
    });
    expect(
      () => db.insert('ledger_entries', {
            'id': 'e1',
            'customer_id': 'c1',
            'entry_type': 'purchase',
            'amount': 0,
            'source_type': 'invoice',
            'occurred_at': now,
            'created_at': now,
          }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('قيود CHECK: نوع قيد غير صالح مرفوض', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('customers', {
      'id': 'c1',
      'name': 'زبون تجريبي',
      'created_at': now,
      'updated_at': now,
    });
    expect(
      () => db.insert('ledger_entries', {
            'id': 'e1',
            'customer_id': 'c1',
            'entry_type': 'gift',
            'amount': 100,
            'source_type': 'invoice',
            'occurred_at': now,
            'created_at': now,
          }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('قيود CHECK: إجمالي سطر مخالف لقاعدة التقريب مرفوض', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('customers', {
      'id': 'c1',
      'name': 'زبون تجريبي',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('invoices', {
      'id': 'inv1',
      'customer_id': 'c1',
      'invoice_number': 1,
      'total_amount': 3000,
      'occurred_at': now,
      'created_at': now,
      'idempotency_key': 'key-1',
    });
    // 1500 × 2000 / 1000 = 3000، لكن الإجمالي المُدخل 2999 مخالف للقاعدة.
    expect(
      () => db.insert('invoice_items', {
            'id': 'it1',
            'invoice_id': 'inv1',
            'product_name': 'سكر',
            'unit': 'كجم',
            'quantity_milli': 1500,
            'unit_price': 2000,
            'line_total': 2999,
          }),
      throwsA(isA<DatabaseException>()),
    );
    // الإجمالي الصحيح 3000 يُقبل.
    await db.insert('invoice_items', {
      'id': 'it2',
      'invoice_id': 'inv1',
      'product_name': 'سكر',
      'unit': 'كجم',
      'quantity_milli': 1500,
      'unit_price': 2000,
      'line_total': 3000,
    });
  });

  test('المفاتيح الخارجية مفعّلة', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(
      () => db.insert('invoices', {
            'id': 'inv-x',
            'customer_id': 'زبون-غير-موجود',
            'invoice_number': 99,
            'total_amount': 100,
            'occurred_at': now,
            'created_at': now,
            'idempotency_key': 'key-x',
          }),
      throwsA(isA<DatabaseException>()),
    );
  });
}
