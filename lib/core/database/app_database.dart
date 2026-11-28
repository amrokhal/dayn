import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

/// فتح قاعدة بيانات DAYN وإنشاؤها عند أول تشغيل.
///
/// - الملف: `dayn.db` في مجلد مستندات التطبيق.
/// - `schemaVersion = 1` (ترقيات مستقبلية عبر `app_meta.schema_version`).
/// - المفاتيح الخارجية مفعّلة (`PRAGMA foreign_keys = ON`).
/// - القيم الافتراضية عند الإنشاء: العملة SDG، اللغة ar، عدّاد الفواتير 0.
///   لا يوجد مفتاح لاسم الدكان ولا لـ PIN — بقرار المستخدم (2026-11-28).
///
/// للاختبارات: مرّر [factory] (مثال: `databaseFactoryFfi`) و[path]
/// (مثال: `inMemoryDatabasePath`) لفتح قاعدة بيانات في الذاكرة.
class AppDatabase {
  AppDatabase._();

  static const String fileName = 'dayn.db';
  static const int schemaVersion = 1;

  static Future<Database> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await getDatabasesPath(), fileName);
    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          for (final statement in Schema.createStatements) {
            await db.execute(statement);
          }
          await db.insert('settings', {
            'key': 'currency',
            'value': 'SDG',
          });
          await db.insert('settings', {
            'key': 'language',
            'value': 'ar',
          });
          await db.insert('settings', {
            'key': 'invoice_counter',
            'value': '0',
          });
          await db.insert('app_meta', {
            'key': 'schema_version',
            'value': '1',
          });
        },
      ),
    );
  }
}
