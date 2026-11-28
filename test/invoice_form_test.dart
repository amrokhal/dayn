import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/data/repositories/customer_repository_impl.dart';
import 'package:dayn/data/repositories/invoice_repository_impl.dart';
import 'package:dayn/data/repositories/ledger_repository_impl.dart';
import 'package:dayn/data/repositories/product_repository_impl.dart';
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
    final customers = SqfliteCustomerRepository();
    await db.transaction((txn) async {
      final customer = await customers.create(txn, name: 'أحمد');
      customerId = customer.id;
    });
    // منتج محفوظ في الذاكرة لاختبار اقتراح الإكمال التلقائي.
    await SqfliteProductRepository().upsertByName(
      db,
      name: 'سكر',
      unit: 'كجم',
      lastUnitPricePiasters: 2000,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> openNewInvoiceScreen(WidgetTester tester) async {
    // سطح اختبار طويل حتى تُبنى كل عناصر القائمة (بما فيها زر الحفظ أسفلها).
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      DaynApp(
        overrides: [
          databaseProvider.overrideWith((ref) async => db),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(StringsAr.customers).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('أحمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(StringsAr.addPurchase));
    await tester.pumpAndSettle();
  }

  testWidgets('إدخال صنف يعرض الإجمالي الحي ويحفظ الفاتورة ويحدّث الرصيد',
      (tester) async {
    await openNewInvoiceScreen(tester);
    expect(find.text(StringsAr.newInvoice), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('item-0-name')),
      'سكر',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-unit')),
      'كجم',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-quantity')),
      '1.5',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-price')),
      '20',
    );
    await tester.pumpAndSettle();

    // 1.5 كجم × 20 جنيهًا = 30 ج.س (إجمالي السطر الحي).
    final lineTotal =
        tester.widget<Text>(find.byKey(const ValueKey('item-0-line-total')));
    expect(lineTotal.data, contains('30 ج.س'));

    await tester.tap(find.byKey(const ValueKey('invoice-save')));
    await tester.pumpAndSettle();

    // عودة لتفاصيل الزبون مع رسالة نجاح.
    expect(find.text(StringsAr.invoiceSaved), findsOneWidget);
    expect(find.text(StringsAr.customerDetails), findsOneWidget);

    // الرصيد في قاعدة البيانات = 3000 قرش.
    final ledger = SqfliteLedgerRepository();
    expect(await ledger.balance(db, customerId), 3000);
  });

  testWidgets('صنفان ثم حذف الثاني قبل الحفظ يحفظ الأول فقط بإجماليه',
      (tester) async {
    await openNewInvoiceScreen(tester);

    // الصنف الأول: سكر 1.5 كجم × 20 جنيهًا = 30 ج.س.
    await tester.enterText(
      find.byKey(const ValueKey('item-0-name')),
      'سكر',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-unit')),
      'كجم',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-quantity')),
      '1.5',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-price')),
      '20',
    );
    await tester.pumpAndSettle();

    // إضافة صنف ثانٍ: علبة صلصة 3 × 5 جنيهات = 15 ج.س.
    await tester.tap(find.text(StringsAr.addItem));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('item-1-name')),
      'علبة صلصة',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-1-unit')),
      'علبة',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-1-quantity')),
      '3',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-1-price')),
      '5',
    );
    await tester.pumpAndSettle();

    // الإجمالي 45 ج.س قبل الحذف.
    expect(find.textContaining('45 ج.س'), findsWidgets);

    // حذف الصنف الثاني قبل الحفظ.
    await tester.tap(find.byKey(const ValueKey('remove-item-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-1-name')), findsNothing);
    expect(find.textContaining('45 ج.س'), findsNothing);
    expect(find.textContaining('30 ج.س'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('invoice-save')));
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.invoiceSaved), findsOneWidget);

    // فاتورة واحدة بصنف واحد فقط في قاعدة البيانات.
    final invoices = SqfliteInvoiceRepository();
    final all = await invoices.invoicesForCustomer(db, customerId);
    expect(all.length, 1);
    expect(all.single.totalAmountPiasters, 3000);
    final items = await invoices.itemsForInvoice(db, all.single.id);
    expect(items.length, 1);
    expect(items.single.productName, 'سكر');
    expect(items.single.lineTotalPiasters, 3000);
    final ledger = SqfliteLedgerRepository();
    expect(await ledger.balance(db, customerId), 3000);
  });

  testWidgets('وحدة نص حر تُكتب كما هي وتُحفظ (رطل لبن)', (tester) async {
    await openNewInvoiceScreen(tester);

    await tester.enterText(
      find.byKey(const ValueKey('item-0-name')),
      'لبن',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-unit')),
      'رطل',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-quantity')),
      '2',
    );
    await tester.enterText(
      find.byKey(const ValueKey('item-0-price')),
      '15',
    );
    await tester.pumpAndSettle();

    // 2 رطل × 15 جنيهًا = 30 ج.س.
    final lineTotal =
        tester.widget<Text>(find.byKey(const ValueKey('item-0-line-total')));
    expect(lineTotal.data, contains('30 ج.س'));

    await tester.tap(find.byKey(const ValueKey('invoice-save')));
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.invoiceSaved), findsOneWidget);

    final invoices = SqfliteInvoiceRepository();
    final all = await invoices.invoicesForCustomer(db, customerId);
    final items = await invoices.itemsForInvoice(db, all.single.id);
    expect(items.single.productName, 'لبن');
    expect(items.single.unit, 'رطل');
    expect(items.single.lineTotalPiasters, 3000);
  });

  testWidgets('اقتراح الإكمال التلقائي يملأ الوحدة والسعر من الذاكرة',
      (tester) async {
    await openNewInvoiceScreen(tester);

    await tester.enterText(
      find.byKey(const ValueKey('item-0-name')),
      'س',
    );
    await tester.pumpAndSettle();

    // خيار 'سكر' يظهر من ذاكرة المنتجات المزروعة في setUp.
    expect(find.text('سكر'), findsOneWidget);
    await tester.tap(find.text('سكر'));
    await tester.pumpAndSettle();

    // الوحدة والسعر امتلآ تلقائيًا من المنتج المحفوظ (كجم، 20 جنيهًا).
    final unitField =
        tester.widget<TextField>(find.byKey(const ValueKey('item-0-unit')));
    expect(unitField.controller?.text, 'كجم');
    final priceField =
        tester.widget<TextField>(find.byKey(const ValueKey('item-0-price')));
    expect(priceField.controller?.text, '20');
  });
}
