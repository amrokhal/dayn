import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/like.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/repositories.dart';

/// تنفيذ [ProductRepository] فوق SQLite.
///
/// المنتجات ذاكرة اقتراحات فقط — لا كتالوج إجباري (FR-06).
class SqfliteProductRepository implements ProductRepository {
  static const _uuid = Uuid();

  @override
  Future<Product> upsertByName(
    DatabaseExecutor db, {
    required String name,
    required String unit,
    required int lastUnitPricePiasters,
  }) async {
    final trimmedName = name.trim();
    final existing = await findByName(db, trimmedName);
    final now = DateTime.now();
    if (existing != null) {
      final updated = existing.copyWith(
        defaultUnit: unit.trim(),
        lastUnitPricePiasters: lastUnitPricePiasters,
        updatedAt: now,
      );
      await db.update(
        'products',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [existing.id],
      );
      return updated;
    }
    final product = Product(
      id: _uuid.v4(),
      name: trimmedName,
      defaultUnit: unit.trim(),
      lastUnitPricePiasters: lastUnitPricePiasters,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('products', product.toMap());
    return product;
  }

  @override
  Future<Product?> findByName(DatabaseExecutor db, String name) async {
    final rows = await db.query(
      'products',
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [name.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  @override
  Future<List<Product>> suggest(DatabaseExecutor db, String prefix) async {
    final query = prefix.trim();
    if (query.isEmpty) return const [];
    final rows = await db.query(
      'products',
      where: "name LIKE ? ESCAPE '\\'",
      whereArgs: ['${escapeLikePattern(query)}%'],
      orderBy: 'name COLLATE NOCASE ASC',
      limit: 10,
    );
    return rows.map(Product.fromMap).toList();
  }

  @override
  Future<List<Product>> listAll(DatabaseExecutor db) async {
    final rows = await db.query(
      'products',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Product.fromMap).toList();
  }
}
