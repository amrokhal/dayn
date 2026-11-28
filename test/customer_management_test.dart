import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/data/repositories/customer_repository_impl.dart';
import 'package:dayn/data/repositories/invoice_repository_impl.dart';
import 'package:dayn/data/repositories/ledger_repository_impl.dart';
import 'package:dayn/data/repositories/payment_repository_impl.dart';
import 'package:dayn/data/repositories/product_repository_impl.dart';
import 'package:dayn/data/repositories/settings_repository_impl.dart';
import 'package:dayn/domain/entities/invoice.dart';
import 'package:dayn/domain/usecases/add_purchase_usecase.dart';
import 'package:dayn/domain/usecases/record_payment_usecase.dart';
import 'package:dayn/l10n/strings_ar.dart';
import 'package:dayn/main.dart';
import 'package:dayn/presentation/providers/providers.dart';
import 'package:dayn/presentation/providers/screen_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('المستودع: تعديل الزبون والأرشفة', () {
    late Database db;
    late SqfliteCustomerRepository customers;
    late SqfliteLedgerRepository ledger;
    late SqfliteInvoiceRepository invoices;
    late SqflitePaymentRepository payments;

    setUp(() async {
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      customers = SqfliteCustomerRepository();
      ledger = SqfliteLedgerRepository();
      invoices = SqfliteInvoiceRepository();
      payments = SqflitePaymentRepository();
    });

    tearDown(() async {
      await db.close();
    });

    test('تعديل الاسم والهاتف والملاحظات يُحفظ ويُقرأ', () async {
      final created = await customers.create(
        db,
        name: 'أحمد',
        phone: '0912345678',
        notes: 'ملاحظة قديمة',
      );
      final edited = created.copyWith(
        name: 'أحمد علي',
        phone: '0999999999',
        notes: 'ملاحظة جديدة',
      );
      await db.transaction((txn) => customers.update(txn, edited));
      final updated = await customers.getById(db, created.id);
      expect(updated, isNotNull);
      expect(updated!.name, 'أحمد علي');
      expect(updated.phone, '0999999999');
      expect(updated.notes, 'ملاحظة جديدة');
      expect(updated.id, created.id);
      // createdAt يُحفظ بالمللي ثانية في SQLite فيفقد الميكروثواني.
      expect(
        updated.createdAt.millisecondsSinceEpoch,
        created.createdAt.millisecondsSinceEpoch,
      );
    });

    test('تعديل الزبون لا يمسّ رصيده ولا سجله', () async {
      final customer = await customers.create(db, name: 'أحمد');
      final addPurchase = AddPurchaseUseCase(
        dbFuture: Future.value(db),
        customers: customers,
        invoices: invoices,
        ledger: ledger,
        products: SqfliteProductRepository(),
        settings: SqfliteSettingsRepository(),
      );
      await addPurchase(
        AddPurchaseInput(
          customerId: customer.id,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '1',
              unitPricePiasters: 3000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      final stored = await customers.getById(db, customer.id);
      await db.transaction((txn) async {
        await customers.update(txn, stored!.copyWith(name: 'أحمد محمد'));
      });
      expect(await ledger.balance(db, customer.id), 3000);
      expect(
        (await invoices.invoicesForCustomer(db, customer.id)).length,
        1,
      );
      expect((await customers.getById(db, customer.id))!.name, 'أحمد محمد');
    });

    test('الأرشفة لا تحذف السجل: الفواتير والدفعات والرصيد تبقى', () async {
      final customer = await customers.create(db, name: 'أحمد');
      final addPurchase = AddPurchaseUseCase(
        dbFuture: Future.value(db),
        customers: customers,
        invoices: invoices,
        ledger: ledger,
        products: SqfliteProductRepository(),
        settings: SqfliteSettingsRepository(),
      );
      final recordPayment = RecordPaymentUseCase(
        dbFuture: Future.value(db),
        customers: customers,
        payments: payments,
        ledger: ledger,
      );
      await addPurchase(
        AddPurchaseInput(
          customerId: customer.id,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '1',
              unitPricePiasters: 3000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      await recordPayment(
        RecordPaymentInput(
          customerId: customer.id,
          amountPiasters: 1000,
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      expect(await ledger.balance(db, customer.id), 2000);

      await customers.archive(db, customer.id);

      // السجل كامل ما زال موجودًا والرصيد لم يتغير.
      expect(await ledger.balance(db, customer.id), 2000);
      expect(
        (await invoices.invoicesForCustomer(db, customer.id)).length,
        1,
      );
      expect(
        (await payments.paymentsForCustomer(db, customer.id)).length,
        1,
      );
      expect(
        (await ledger.entriesForCustomer(db, customer.id)).length,
        2,
      );
      final stored = await customers.getById(db, customer.id);
      expect(stored, isNotNull);
      expect(stored!.isArchived, isTrue);

      // مخفي من القائمة الافتراضية، ظاهر عند تضمين المؤرشفين.
      expect(await customers.list(db), isEmpty);
      expect((await customers.list(db, includeArchived: true)).length, 1);

      // إلغاء الأرشفة يعيده للقائمة الافتراضية.
      await customers.unarchive(db, customer.id);
      expect((await customers.list(db)).length, 1);
      expect((await customers.getById(db, customer.id))!.isArchived, isFalse);
    });

    test('البحث بالاسم يصفّي القائمة', () async {
      await customers.create(db, name: 'أحمد');
      await customers.create(db, name: 'محمد');
      await customers.create(db, name: 'خالد');

      final found = await customers.list(db, search: 'أح');
      expect(found.map((c) => c.name), ['أحمد']);
      expect((await customers.list(db, search: 'محمد')).length, 1);
      expect((await customers.list(db)).length, 3);
    });
  });

  group('المزود: قائمة الزبائن بالأرصدة من الدفتر', () {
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

    test('البحث يصفّي والرصيد يأتي من دفتر القيود', () async {
      final customers = SqfliteCustomerRepository();
      final ledger = SqfliteLedgerRepository();
      final addPurchase = AddPurchaseUseCase(
        dbFuture: Future.value(db),
        customers: customers,
        invoices: SqfliteInvoiceRepository(),
        ledger: ledger,
        products: SqfliteProductRepository(),
        settings: SqfliteSettingsRepository(),
      );
      final ahmed = await customers.create(db, name: 'أحمد');
      final mohamed = await customers.create(db, name: 'محمد');
      await addPurchase(
        AddPurchaseInput(
          customerId: ahmed.id,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '1',
              unitPricePiasters: 2000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWith((ref) async => db),
        ],
      );
      addTearDown(container.dispose);

      final all = await container.read(customersProvider('').future);
      expect(all.length, 2);
      expect(
        all.firstWhere((c) => c.customer.id == ahmed.id).balancePiasters,
        2000,
      );
      expect(
        all.firstWhere((c) => c.customer.id == mohamed.id).balancePiasters,
        0,
      );

      final filtered = await container.read(customersProvider('مح').future);
      expect(filtered.map((c) => c.customer.name), ['محمد']);
    });
  });

  group('الواجهة: إضافة وتعديل وأرشفة وبحث', () {
    late Database db;

    setUp(() async {
      db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: inMemoryDatabasePath,
      );
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> pumpApp(WidgetTester tester) async {
      // سطح اختبار طويل حتى تكون كل عناصر القائمة مرئية ولا يغطي
      // زر الإجراء العائم العناصر السفلية عند النقر عليها.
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
    }

    Future<void> seedCustomer(String name, {String? phone}) async {
      final customers = SqfliteCustomerRepository();
      await db.transaction(
        (txn) => customers.create(txn, name: name, phone: phone),
      );
    }

    Finder customersSearchField() => find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == StringsAr.searchCustomersHint,
        );

    testWidgets('إضافة زبون من الحوار يظهر في القائمة', (tester) async {
      await pumpApp(tester);
      expect(find.text(StringsAr.noCustomersYet), findsOneWidget);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('customer-form-name')),
        'أحمد',
      );
      await tester.enterText(
        find.byKey(const ValueKey('customer-form-phone')),
        '0912345678',
      );
      await tester.tap(find.text(StringsAr.save));
      await tester.pumpAndSettle();

      expect(find.text(StringsAr.customerAdded), findsOneWidget);
      expect(find.text('أحمد'), findsOneWidget);
      expect(find.text('0912345678'), findsOneWidget);
    });

    testWidgets('اسم فارغ في حوار الإضافة يُرفض ولا يُحفظ شيء',
        (tester) async {
      await pumpApp(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(StringsAr.save));
      await tester.pumpAndSettle();

      expect(find.text(StringsAr.errorEmptyCustomerName), findsOneWidget);
      expect(find.text(StringsAr.noCustomersYet), findsOneWidget);
    });

    testWidgets('تعديل زبون من شاشة التفاصيل يحدّث الاسم والهاتف',
        (tester) async {
      await seedCustomer('أحمد', phone: '0912345678');
      await pumpApp(tester);

      await tester.tap(find.text('أحمد'));
      await tester.pumpAndSettle();
      expect(find.text(StringsAr.customerDetails), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('edit-customer-button')));
      await tester.pumpAndSettle();
      expect(find.text(StringsAr.editCustomer), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('customer-form-name')),
        'أحمد علي',
      );
      await tester.enterText(
        find.byKey(const ValueKey('customer-form-phone')),
        '0999999999',
      );
      await tester.tap(find.text(StringsAr.save));
      await tester.pumpAndSettle();

      expect(find.text(StringsAr.customerUpdated), findsOneWidget);
      expect(find.text('أحمد علي'), findsOneWidget);
      expect(find.text('0999999999'), findsOneWidget);
    });

    testWidgets('تعديل الاسم إلى فارغ يُرفض ويبقى الاسم القديم',
        (tester) async {
      await seedCustomer('أحمد');
      await pumpApp(tester);

      await tester.tap(find.text('أحمد'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit-customer-button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('customer-form-name')),
        '   ',
      );
      await tester.tap(find.text(StringsAr.save));
      await tester.pumpAndSettle();

      expect(find.text(StringsAr.errorEmptyCustomerName), findsOneWidget);
      await tester.tap(find.text(StringsAr.cancel));
      await tester.pumpAndSettle();
      expect(find.text('أحمد'), findsOneWidget);
    });

    testWidgets('البحث يصفّي القائمة فورًا', (tester) async {
      await seedCustomer('أحمد');
      await seedCustomer('محمد');
      await seedCustomer('خالد');
      await pumpApp(tester);

      await tester.enterText(customersSearchField(), 'مح');
      await tester.pumpAndSettle();

      expect(find.text('محمد'), findsOneWidget);
      expect(find.text('أحمد'), findsNothing);
      expect(find.text('خالد'), findsNothing);
    });

    testWidgets('الأرشفة تخفي الزبون من القائمة وتظهره في قسم المؤرشفين',
        (tester) async {
      await seedCustomer('أحمد');
      await pumpApp(tester);

      await tester.tap(find.byTooltip(StringsAr.archive));
      await tester.pumpAndSettle();

      expect(find.text('أحمد'), findsNothing);
      expect(find.text(StringsAr.noCustomersYet), findsOneWidget);
      expect(
        find.textContaining(StringsAr.archivedCustomers),
        findsOneWidget,
      );

      // فتح قسم المؤرشفين ثم إلغاء الأرشفة يعيد الزبون للقائمة.
      // (العناصر أسفل القائمة قد تكون خارج نافذة العرض في الاختبار،
      // لذا نمرّرها إلى العرض قبل النقر عليها).
      await tester.ensureVisible(
        find.textContaining(StringsAr.archivedCustomers),
      );
      await tester.pumpAndSettle();
      await tester
          .tap(find.textContaining(StringsAr.archivedCustomers));
      await tester.pumpAndSettle();
      expect(find.text('أحمد'), findsOneWidget);
      await tester.ensureVisible(find.text(StringsAr.unarchive));
      await tester.pumpAndSettle();
      await tester.tap(find.text(StringsAr.unarchive));
      await tester.pumpAndSettle();
      expect(find.text('أحمد'), findsOneWidget);
      expect(find.textContaining(StringsAr.archivedCustomers), findsNothing);
    });

    testWidgets('الترتيب بالرصيد يضع الأعلى دينًا أولًا', (tester) async {
      // محمد عليه 10 جنيهات، أحمد بلا دين — الترتيب بالاسم عكس الترتيب بالرصيد.
      final customers = SqfliteCustomerRepository();
      final addPurchase = AddPurchaseUseCase(
        dbFuture: Future.value(db),
        customers: customers,
        invoices: SqfliteInvoiceRepository(),
        ledger: SqfliteLedgerRepository(),
        products: SqfliteProductRepository(),
        settings: SqfliteSettingsRepository(),
      );
      await customers.create(db, name: 'أحمد');
      final mohamed = await customers.create(db, name: 'محمد');
      await addPurchase(
        AddPurchaseInput(
          customerId: mohamed.id,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '1',
              unitPricePiasters: 1000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      await pumpApp(tester);

      // الافتراضي بالاسم: أحمد قبل محمد.
      var ahmedY = tester.getTopLeft(find.text('أحمد')).dy;
      var mohamedY = tester.getTopLeft(find.text('محمد')).dy;
      expect(ahmedY, lessThan(mohamedY));

      // الترتيب بالرصيد: محمد (1000 قرش) يصبح أولًا.
      await tester.tap(
        find.byWidgetPredicate((w) => w is DropdownButton),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(StringsAr.sortByBalance));
      await tester.pumpAndSettle();
      ahmedY = tester.getTopLeft(find.text('أحمد')).dy;
      mohamedY = tester.getTopLeft(find.text('محمد')).dy;
      expect(mohamedY, lessThan(ahmedY));
    });
  });
}
