import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/data/repositories/customer_repository_impl.dart';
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

  late Database db;
  late String customerId;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    // زرع زبون عبر المستودع الحقيقي داخل معاملة.
    final customers = SqfliteCustomerRepository();
    await db.transaction((txn) async {
      final customer = await customers.create(
        txn,
        name: 'أحمد',
        phone: '0912345678',
      );
      customerId = customer.id;
    });
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      DaynApp(
        overrides: [
          databaseProvider.overrideWith((ref) async => db),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('التطبيق يفتح RTL وشريط التنقل يعرض التبويبات الأربعة',
      (tester) async {
    await pumpApp(tester);

    final directionality =
        tester.widget<Directionality>(find.byType(Directionality).first);
    expect(directionality.textDirection, TextDirection.rtl);

    expect(find.text(StringsAr.dashboard), findsWidgets);
    expect(find.text(StringsAr.customers), findsWidgets);
    expect(find.text(StringsAr.products), findsWidgets);
    expect(find.text(StringsAr.reports), findsWidgets);
    expect(customerId, isNotEmpty);
  });

  testWidgets('التنقل بين التبويبات الأربعة يفتح الشاشة الصحيحة',
      (tester) async {
    await pumpApp(tester);

    // الزبائن.
    await tester.tap(find.text(StringsAr.customers).first);
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.addCustomer), findsWidgets);
    expect(find.text('أحمد'), findsOneWidget);

    // المنتجات.
    await tester.tap(find.text(StringsAr.products).first);
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.productsNote), findsOneWidget);

    // التقارير.
    await tester.tap(find.text(StringsAr.reports).first);
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.thisMonth), findsOneWidget);

    // لوحة التحكم.
    await tester.tap(find.text(StringsAr.dashboard).first);
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.totalOutstanding), findsOneWidget);
  });

  testWidgets('أيقونة الإعدادات تفتح شاشة الإعدادات', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text(StringsAr.currencyValue), findsOneWidget);
    expect(find.text(StringsAr.languageValue), findsOneWidget);
    expect(find.textContaining(StringsAr.versionValue), findsOneWidget);
  });

  testWidgets('الزبون المزروع يظهر في قائمة الزبائن', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text(StringsAr.customers).first);
    await tester.pumpAndSettle();

    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('0912345678'), findsOneWidget);
  });
}
