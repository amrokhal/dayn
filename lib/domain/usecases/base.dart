import 'package:sqflite/sqflite.dart';

/// أساس حالات الاستخدام المالية.
///
/// كل عملية مالية تُنفَّذ داخل معاملة قاعدة بيانات واحدة (F-01 / F-02):
/// أي فشل يلغي كل الكتابات معًا.
abstract class DatabaseUseCase {
  final Future<Database> dbFuture;

  const DatabaseUseCase({required this.dbFuture});

  Future<T> inTransaction<T>(Future<T> Function(Transaction txn) work) async {
    final db = await dbFuture;
    return db.transaction(work);
  }
}
