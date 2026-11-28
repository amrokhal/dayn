import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';

/// خطأ في ملف نسخة احتياطية (تالف أو ليس قاعدة بيانات DAYN صالحة).
class BackupValidationException implements Exception {
  final String message;
  const BackupValidationException(this.message);

  @override
  String toString() => 'BackupValidationException: $message';
}

/// النسخ الاحتياطي والاستعادة لقاعدة بيانات DAYN (ملف SQLite كامل).
///
/// - التصدير: نسخ ملف `dayn.db` إلى ملف باسم مؤرّخ بعد التحقق من سلامته.
/// - الاستعادة: التحقق الكامل من ملف النسخة **قبل** استبدال قاعدة
///   البيانات الحالية؛ ملف تالف يُرفض دون المساس بالبيانات.
/// - المتصل مسؤول عن إغلاق قاعدة البيانات المفتوحة قبل الاستعادة
///   وإعادة فتحها بعدها (انظر شاشة الإعدادات).
class BackupService {
  BackupService._();

  static const List<String> requiredTables = [
    'customers',
    'products',
    'ledger_entries',
    'invoices',
    'invoice_items',
    'payments',
    'settings',
    'app_meta',
  ];

  /// مسار ملف قاعدة البيانات الحالي.
  static Future<String> databasePath() async {
    return p.join(await getDatabasesPath(), AppDatabase.fileName);
  }

  /// اسم ملف النسخة الاحتياطية: `dayn-backup-YYYY-MM-DD-HHmm.db`.
  static String backupFileName(DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'dayn-backup-${now.year}-${two(now.month)}-${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}.db';
  }

  /// التحقق من ملف نسخة احتياطية:
  /// - الملف موجود وحجمه > 0 وتبدأ بايتاته بترويسة SQLite.
  /// - يُفتح للقراءة فقط، و`PRAGMA integrity_check` يعيد `ok`.
  /// - يحتوي كل الجداول المطلوبة، و`app_meta.schema_version` = '1'.
  /// يرمي [BackupValidationException] عند أي فشل.
  ///
  /// [factory] للاختبارات على مضيف لينكس (مثال:
  /// `databaseFactoryFfiNoIsolate`)؛ الافتراضي مصنع sqflite للجوال.
  static Future<void> validateBackupFile(
    String path, {
    DatabaseFactory? factory,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const BackupValidationException('الملف غير موجود');
    }
    if (await file.length() == 0) {
      throw const BackupValidationException('الملف فارغ');
    }
    final header = await file.openRead(0, 16).first;
    // ترويسة SQLite هي «SQLite format 3» متبوعة ببايت NUL.
    if (header.length < 15 ||
        String.fromCharCodes(header.sublist(0, 15)) !=
            'SQLite format 3') {
      throw const BackupValidationException('الملف ليس قاعدة بيانات SQLite');
    }

    Database? db;
    try {
      db = await (factory ?? databaseFactory).openDatabase(
        path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final integrity = await db.rawQuery('PRAGMA integrity_check');
      final ok = integrity.isNotEmpty && integrity.first.values.first == 'ok';
      if (!ok) {
        throw const BackupValidationException(
          'فحص سلامة قاعدة البيانات فشل',
        );
      }
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final names = tables.map((row) => row['name'] as String).toSet();
      for (final table in requiredTables) {
        if (!names.contains(table)) {
          throw BackupValidationException(
            'الجدول المفقود في النسخة: $table',
          );
        }
      }
      final version = await db.query(
        'app_meta',
        columns: ['value'],
        where: "key = 'schema_version'",
      );
      if (version.isEmpty || version.first['value'] != '1') {
        throw const BackupValidationException(
          'إصدار مخطط غير معروف في النسخة',
        );
      }
    } on BackupValidationException {
      rethrow;
    } catch (e) {
      throw BackupValidationException('تعذّر قراءة ملف النسخة: $e');
    } finally {
      await db?.close();
    }
  }

  /// تصدير نسخة احتياطية: يتحقق من قاعدة البيانات الحالية أولًا، ثم
  /// ينسخها إلى [destinationDir] باسم مؤرّخ، ويعيد الملف الناتج.
  static Future<File> exportBackup({
    required String dbPath,
    required Directory destinationDir,
    DatabaseFactory? factory,
  }) async {
    await validateBackupFile(dbPath, factory: factory);
    final file = File(
      p.join(destinationDir.path, backupFileName(DateTime.now())),
    );
    await File(dbPath).copy(file.path);
    // تحقق أخير من النسخة المنسوخة نفسها قبل تسليمها.
    await validateBackupFile(file.path, factory: factory);
    return file;
  }

  /// استعادة نسخة احتياطية: يتحقق من الملف أولًا، ثم يستبدل به ملف
  /// قاعدة البيانات الحالي. لا يُستبدل شيء إذا فشل التحقق.
  static Future<void> restoreBackup({
    required String backupPath,
    required String dbPath,
    DatabaseFactory? factory,
  }) async {
    await validateBackupFile(backupPath, factory: factory);
    await File(backupPath).copy(dbPath);
    // تحقق أن الملف المستعاد سليم بعد النسخ.
    await validateBackupFile(dbPath, factory: factory);
  }
}
