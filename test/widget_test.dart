import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/l10n/strings_ar.dart';
import 'package:dayn/main.dart';
import 'package:dayn/presentation/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  testWidgets('تطبيق داين يفتح بالعربية RTL على لوحة التحكم',
      (tester) async {
    final db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    addTearDown(() async => db.close());

    await tester.pumpWidget(
      DaynApp(
        overrides: [
          databaseProvider.overrideWith((ref) async => db),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(StringsAr.dashboard), findsWidgets);
    final directionality =
        tester.widget<Directionality>(find.byType(Directionality).first);
    expect(directionality.textDirection, TextDirection.rtl);
  });
}
