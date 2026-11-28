import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/like.dart';
import '../../core/errors.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/repositories.dart';

/// تنفيذ [CustomerRepository] فوق SQLite.
///
/// حدود أطوال النصوص (المرحلة 9): اسم بلا حد كان يقبل ميجابايتات من
/// النص في قاعدة البيانات؛ الحدود هنا سخية (100/30/500 حرفًا) وتُفرض
/// أيضًا في حوار الزبون عبر `maxLength`.
class SqfliteCustomerRepository implements CustomerRepository {
  static const _uuid = Uuid();

  /// أقصى طول لاسم الزبون / الهاتف / الملاحظات.
  static const int maxNameLength = 100;
  static const int maxPhoneLength = 30;
  static const int maxNotesLength = 500;

  static void _validateLengths({
    required String name,
    String? phone,
    String? notes,
  }) {
    if (name.trim().isEmpty) {
      throw const InvalidInputException('اسم الزبون مطلوب');
    }
    if (name.trim().length > maxNameLength) {
      throw const InvalidInputException('اسم الزبون طويل جدًا');
    }
    if (phone != null && phone.trim().length > maxPhoneLength) {
      throw const InvalidInputException('رقم الهاتف طويل جدًا');
    }
    if (notes != null && notes.trim().length > maxNotesLength) {
      throw const InvalidInputException('الملاحظات طويلة جدًا');
    }
  }

  @override
  Future<Customer> create(
    DatabaseExecutor db, {
    required String name,
    String? phone,
    String? notes,
  }) async {
    _validateLengths(name: name, phone: phone, notes: notes);
    final now = DateTime.now();
    final customer = Customer(
      id: _uuid.v4(),
      name: name.trim(),
      phone: phone?.trim().isEmpty == true ? null : phone?.trim(),
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('customers', customer.toMap());
    return customer;
  }

  @override
  Future<Customer?> getById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'customers',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Customer.fromMap(rows.first);
  }

  @override
  Future<List<Customer>> list(
    DatabaseExecutor db, {
    String? search,
    bool includeArchived = false,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (!includeArchived) {
      where.add('is_archived = 0');
    }
    final query = search?.trim();
    if (query != null && query.isNotEmpty) {
      // هروب `%` و`_` حتى لا تُفسَّر كأحرف بدل في LIKE (المرحلة 9).
      where.add("name LIKE ? ESCAPE '\\'");
      args.add('%${escapeLikePattern(query)}%');
    }
    final rows = await db.query(
      'customers',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Customer.fromMap).toList();
  }

  @override
  Future<void> update(DatabaseExecutor db, Customer customer) async {
    _validateLengths(
      name: customer.name,
      phone: customer.phone,
      notes: customer.notes,
    );
    final updated = customer.copyWith(updatedAt: DateTime.now());
    await db.update(
      'customers',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [customer.id],
    );
  }

  @override
  Future<void> archive(DatabaseExecutor db, String id) async {
    await db.update(
      'customers',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> unarchive(DatabaseExecutor db, String id) async {
    await db.update(
      'customers',
      {
        'is_archived': 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
