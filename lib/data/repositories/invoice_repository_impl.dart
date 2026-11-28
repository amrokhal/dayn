import 'package:sqflite/sqflite.dart';

import '../../domain/entities/invoice.dart';
import '../../domain/repositories/repositories.dart';

/// تنفيذ [InvoiceRepository] فوق SQLite.
///
/// ملاحظة: لا يوجد أي `DELETE` هنا — الإلغاء عبر `markVoid` فقط (F-10).
class SqfliteInvoiceRepository implements InvoiceRepository {
  @override
  Future<void> insert(DatabaseExecutor db, Invoice invoice) async {
    await db.insert('invoices', invoice.toMap());
  }

  @override
  Future<void> insertItems(
    DatabaseExecutor db,
    String invoiceId,
    List<InvoiceItem> items,
  ) async {
    for (final item in items) {
      await db.insert('invoice_items', item.toMap());
    }
  }

  @override
  Future<Invoice?> getById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'invoices',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final invoice = Invoice.fromMap(rows.first);
    final items = await itemsForInvoice(db, id);
    return invoice.copyWith(items: items);
  }

  @override
  Future<Invoice?> getByIdempotencyKey(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'invoices',
      where: 'idempotency_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final invoice = Invoice.fromMap(rows.first);
    final items = await itemsForInvoice(db, invoice.id);
    return invoice.copyWith(items: items);
  }

  @override
  Future<List<InvoiceItem>> itemsForInvoice(
    DatabaseExecutor db,
    String invoiceId,
  ) async {
    final rows = await db.query(
      'invoice_items',
      where: 'invoice_id = ?',
      whereArgs: [invoiceId],
      orderBy: 'sort_order ASC',
    );
    return rows.map(InvoiceItem.fromMap).toList();
  }

  @override
  Future<Map<String, List<InvoiceItem>>> itemsForInvoices(
    DatabaseExecutor db,
    List<String> invoiceIds,
  ) async {
    if (invoiceIds.isEmpty) return const {};
    final placeholders = List.filled(invoiceIds.length, '?').join(', ');
    final rows = await db.query(
      'invoice_items',
      where: 'invoice_id IN ($placeholders)',
      whereArgs: invoiceIds,
      orderBy: 'invoice_id ASC, sort_order ASC',
    );
    final result = <String, List<InvoiceItem>>{};
    for (final row in rows) {
      final item = InvoiceItem.fromMap(row);
      (result[item.invoiceId] ??= []).add(item);
    }
    return result;
  }

  @override
  Future<List<Invoice>> invoicesForCustomer(
    DatabaseExecutor db,
    String customerId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final rows = await db.query(
      'invoices',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'occurred_at DESC, created_at DESC',
      limit: limit,
      offset: offset,
    );
    // الأصناف تُحمَّل مع كل فاتورة، مثل getById — وإلا يرجع المستدعي
    // فواتير بقائمة أصناف فارغة (اكتُشف في اختبار المرحلة 8، الحالة 10).
    // استعلام واحد لكل الفواتير بدل استعلام لكل فاتورة (المرحلة 9).
    final invoices = rows.map(Invoice.fromMap).toList();
    final itemsByInvoice = await itemsForInvoices(
      db,
      invoices.map((invoice) => invoice.id).toList(),
    );
    return invoices
        .map(
          (invoice) => invoice.copyWith(
            items: itemsByInvoice[invoice.id] ?? const [],
          ),
        )
        .toList();
  }

  @override
  Future<void> markVoid(
    DatabaseExecutor db,
    String id, {
    required String reason,
  }) async {
    await db.update(
      'invoices',
      {'is_void': 1, 'void_reason': reason},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
