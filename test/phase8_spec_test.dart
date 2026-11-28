import 'dart:io';

import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/core/errors.dart';
import 'package:dayn/data/repositories/customer_repository_impl.dart';
import 'package:dayn/data/repositories/invoice_repository_impl.dart';
import 'package:dayn/data/repositories/ledger_repository_impl.dart';
import 'package:dayn/data/repositories/payment_repository_impl.dart';
import 'package:dayn/data/repositories/product_repository_impl.dart';
import 'package:dayn/data/repositories/settings_repository_impl.dart';
import 'package:dayn/domain/entities/invoice.dart';
import 'package:dayn/domain/usecases/add_purchase_usecase.dart';
import 'package:dayn/domain/usecases/record_correction_usecase.dart';
import 'package:dayn/domain/usecases/record_payment_usecase.dart';
import 'package:dayn/domain/usecases/void_invoice_usecase.dart';
import 'package:dayn/l10n/strings_ar.dart';
import 'package:dayn/main.dart';
import 'package:dayn/presentation/providers/providers.dart';
import 'package:dayn/services/backup_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// المرحلة 8 — الاختبار الشامل: حالات المواصفات §8 الاثنتا عشرة.
///
/// كل حالة من §8 لها اختبار مستقل هنا (بعضها مُغطًّى أيضًا في ملفات
/// سابقة — هنا تُعاد كحزمة تحقق واحدة من المواصفات نفسها).
/// الحالة 10 تستخدم قاعدة ملف حقيقية (قاعدة الذاكرة تختفي عند الإغلاق).
/// الحالة 12 اختبار واجهة؛ الزرع داخل جسم الاختبار عبر `runAsync`
/// (درس المرحلة 7 §4: المعاملات تتجمد في FakeAsync).
void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;
  late AddPurchaseUseCase addPurchase;
  late RecordPaymentUseCase recordPayment;
  late VoidInvoiceUseCase voidInvoice;
  late RecordCorrectionUseCase recordCorrection;
  late SqfliteCustomerRepository customers;
  late SqfliteLedgerRepository ledger;
  late SqfliteInvoiceRepository invoices;
  late SqflitePaymentRepository payments;
  late SqfliteProductRepository products;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final dbFuture = Future.value(db);
    customers = SqfliteCustomerRepository();
    ledger = SqfliteLedgerRepository();
    invoices = SqfliteInvoiceRepository();
    payments = SqflitePaymentRepository();
    products = SqfliteProductRepository();
    final settings = SqfliteSettingsRepository();
    addPurchase = AddPurchaseUseCase(
      dbFuture: dbFuture,
      customers: customers,
      invoices: invoices,
      ledger: ledger,
      products: products,
      settings: settings,
    );
    recordPayment = RecordPaymentUseCase(
      dbFuture: dbFuture,
      customers: customers,
      payments: payments,
      ledger: ledger,
    );
    voidInvoice = VoidInvoiceUseCase(
      dbFuture: dbFuture,
      invoices: invoices,
      ledger: ledger,
    );
    recordCorrection = RecordCorrectionUseCase(
      dbFuture: dbFuture,
      customers: customers,
      ledger: ledger,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> createCustomer({
    String name = 'أحمد',
    String? phone,
  }) async {
    final customer =
        await customers.create(db, name: name, phone: phone);
    return customer.id;
  }

  Future<Invoice> buy(
    String customerId, {
    required List<InvoiceItemInput> items,
  }) async {
    return addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: items,
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
  }

  group('المواصفات §8 — الحالات الاثنتا عشرة', () {
    test('1. إضافة زبون جديد', () async {
      final id = await createCustomer(name: 'أحمد', phone: '0912345678');
      final stored = await customers.getById(db, id);
      expect(stored, isNotNull);
      expect(stored!.name, 'أحمد');
      expect(stored.phone, '0912345678');
      expect(stored.isArchived, isFalse);
      // رصيد الزبون الجديد صفر ويظهر في القائمة.
      expect(await ledger.balance(db, id), 0);
      final all = await customers.list(db);
      expect(all.map((c) => c.id), contains(id));
    });

    test('2. إضافة عدة منتجات في فاتورة واحدة', () async {
      final customerId = await createCustomer();
      final invoice = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1.5',
          unitPricePiasters: 2000,
        ),
        InvoiceItemInput(
          productName: 'علبة صلصة',
          unit: 'علبة',
          quantityText: '3',
          unitPricePiasters: 500,
        ),
        InvoiceItemInput(
          productName: 'رطل لبن',
          unit: 'رطل',
          quantityText: '2',
          unitPricePiasters: 1500,
        ),
      ]);
      expect(invoice.items.length, 3);
      final stored = await invoices.getById(db, invoice.id);
      expect(stored!.items.length, 3);
      expect(
        stored.items.map((i) => i.productName),
        ['سكر', 'علبة صلصة', 'رطل لبن'],
      );
      // وحدة النص الحر محفوظة كما كُتبت.
      expect(stored.items[2].unit, 'رطل');
    });

    test('3. حساب إجمالي الفاتورة (مع التقريب)', () async {
      final customerId = await createCustomer();
      final invoice = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1.5',
          unitPricePiasters: 2000,
        ),
        InvoiceItemInput(
          productName: 'علبة صلصة',
          unit: 'علبة',
          quantityText: '3',
          unitPricePiasters: 500,
        ),
      ]);
      // 3000 + 1500 = 4500 قرش.
      expect(invoice.totalAmountPiasters, 4500);
      expect(invoice.items[0].lineTotalPiasters, 3000);
      expect(invoice.items[1].lineTotalPiasters, 1500);
      expect(await ledger.balance(db, customerId), 4500);

      // التقريب: 0.333 كجم × 1000 قرش = 333 قرشًا ((333×1000+500)/1000).
      final rounding = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '0.333',
          unitPricePiasters: 1000,
        ),
      ]);
      expect(rounding.items.single.lineTotalPiasters, 333);
    });

    test('4. تسجيل دفعة جزئية', () async {
      final customerId = await createCustomer();
      await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 5000,
        ),
      ]);
      final payment = await recordPayment(
        RecordPaymentInput(
          customerId: customerId,
          amountPiasters: 2000,
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      expect(payment.amountPiasters, 2000);
      expect(await ledger.balance(db, customerId), 3000);
      final stored = await payments.getById(db, payment.id);
      expect(stored, isNotNull);
    });

    test('5. تسجيل دفعة كاملة تصفّر الرصيد', () async {
      final customerId = await createCustomer();
      await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 3000,
        ),
      ]);
      await recordPayment(
        RecordPaymentInput(
          customerId: customerId,
          amountPiasters: 3000,
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      expect(await ledger.balance(db, customerId), 0);
      expect(await ledger.debtorCount(db), 0);
    });

    test('6. تحديث الأرصدة بعد كل عملية', () async {
      final c1 = await createCustomer(name: 'أحمد');
      final c2 = await createCustomer(name: 'محمد');
      await buy(c1, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 3000,
        ),
      ]);
      await buy(c2, items: const [
        InvoiceItemInput(
          productName: 'رطل لبن',
          unit: 'رطل',
          quantityText: '1',
          unitPricePiasters: 2000,
        ),
      ]);
      expect(await ledger.totalOutstanding(db), 5000);
      expect(await ledger.debtorCount(db), 2);

      await recordPayment(
        RecordPaymentInput(
          customerId: c2,
          amountPiasters: 2000,
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      // رصيد محمد صفر؛ رصيد أحمد لم يتأثر.
      expect(await ledger.balance(db, c2), 0);
      expect(await ledger.balance(db, c1), 3000);
      expect(await ledger.totalOutstanding(db), 3000);
      expect(await ledger.debtorCount(db), 1);
      expect(await ledger.totalPayments(db), 2000);
    });

    test('7. تعديل سعر منتج لا يغيّر الفواتير التاريخية', () async {
      final customerId = await createCustomer();
      final invoice = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 2000,
        ),
      ]);
      await products.upsertByName(
        db,
        name: 'سكر',
        unit: 'كجم',
        lastUnitPricePiasters: 5000,
      );
      final stored = await invoices.getById(db, invoice.id);
      expect(stored!.items.single.unitPricePiasters, 2000);
      expect(stored.items.single.lineTotalPiasters, 2000);
      expect(stored.totalAmountPiasters, 2000);
      expect(await ledger.balance(db, customerId), 2000);
      // فاتورة جديدة بعد تغيير السعر تستخدم السعر الجديد.
      final second = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 5000,
        ),
      ]);
      expect(second.items.single.lineTotalPiasters, 5000);
      expect(await ledger.balance(db, customerId), 7000);
    });

    test('8. كميات وأسعار غير صالحة تُرفض دون أي كتابة', () async {
      final customerId = await createCustomer();
      Future<void> expectRejected(List<InvoiceItemInput> items) async {
        expect(
          () => buy(customerId, items: items),
          throwsA(isA<InvalidInputException>()),
        );
      }

      await expectRejected(const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '0',
          unitPricePiasters: 1000,
        ),
      ]);
      await expectRejected(const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '-2',
          unitPricePiasters: 1000,
        ),
      ]);
      await expectRejected(const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: 'abc',
          unitPricePiasters: 1000,
        ),
      ]);
      await expectRejected(const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: -5,
        ),
      ]);
      await expectRejected(const [
        InvoiceItemInput(
          productName: '',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 1000,
        ),
      ]);
      await expectRejected(const []);
      // دفعة صفر أو سالبة أو تتجاوز الرصيد.
      expect(
        () => recordPayment(
          RecordPaymentInput(
            customerId: customerId,
            amountPiasters: 0,
            occurredAt: DateTime(2026, 11, 28),
          ),
        ),
        throwsA(isA<InvalidInputException>()),
      );
      expect(
        () => recordPayment(
          RecordPaymentInput(
            customerId: customerId,
            amountPiasters: -100,
            occurredAt: DateTime(2026, 11, 28),
          ),
        ),
        throwsA(isA<InvalidInputException>()),
      );
      // لا شيء كُتب إطلاقًا.
      expect(await invoices.invoicesForCustomer(db, customerId), isEmpty);
      expect(await ledger.entriesForCustomer(db, customerId), isEmpty);
      expect(await ledger.balance(db, customerId), 0);
    });

    test('9. تصحيح معاملة خاطئة يحفظ السجل ويعدّل الرصيد', () async {
      final customerId = await createCustomer();
      final invoice = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'سكر',
          unit: 'كجم',
          quantityText: '1',
          unitPricePiasters: 3000,
        ),
      ]);
      // تصحيح موثّق: خصم 500 قرش متفق عليه.
      await recordCorrection(
        customerId: customerId,
        amountPiasters: -500,
        note: 'خصم متفق عليه',
        occurredAt: DateTime(2026, 11, 28),
      );
      expect(await ledger.balance(db, customerId), 2500);
      // الفاتورة الأصلية لم تُمسّ.
      final stored = await invoices.getById(db, invoice.id);
      expect(stored!.totalAmountPiasters, 3000);
      expect(stored.isVoid, isFalse);

      // إلغاء فاتورة خاطئة: قيد عكسي موثّق، والفاتورة تبقى محفوظة.
      final wrong = await buy(customerId, items: const [
        InvoiceItemInput(
          productName: 'علبة صلصة',
          unit: 'علبة',
          quantityText: '1',
          unitPricePiasters: 1000,
        ),
      ]);
      expect(await ledger.balance(db, customerId), 3500);
      await voidInvoice(wrong.id, reason: 'فاتورة خاطئة');
      expect(await ledger.balance(db, customerId), 2500);
      final voided = await invoices.getById(db, wrong.id);
      expect(voided!.isVoid, isTrue);
      expect(voided.items.length, 1);
      final entries = await ledger.entriesForCustomer(db, customerId);
      expect(
        entries.where((e) => e.entryType == 'reversal').length,
        1,
      );
    });

    test('11. تصدير نسخة احتياطية ثم استعادتها تعيد البيانات', () async {
      final temp = await Directory.systemTemp.createTemp('dayn-phase8-');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final fileDbPath = p.join(temp.path, 'dayn.db');
      final fileDb = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: fileDbPath,
      );
      final fileDbFuture = Future.value(fileDb);
      final fileAddPurchase = AddPurchaseUseCase(
        dbFuture: fileDbFuture,
        customers: customers,
        invoices: invoices,
        ledger: ledger,
        products: products,
        settings: SqfliteSettingsRepository(),
      );
      final fileCustomer =
          await customers.create(fileDb, name: 'أحمد');
      await fileAddPurchase(
        AddPurchaseInput(
          customerId: fileCustomer.id,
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
      await fileDb.close();

      final backupDir = Directory(p.join(temp.path, 'backups'))
        ..createSync();
      final backupFile = await BackupService.exportBackup(
        dbPath: fileDbPath,
        destinationDir: backupDir,
        factory: databaseFactoryFfi,
      );
      expect(await backupFile.exists(), isTrue);

      // استعادة إلى ملف جديد وفتحه: البيانات كما كانت.
      final restoredPath = p.join(temp.path, 'restored.db');
      await BackupService.restoreBackup(
        backupPath: backupFile.path,
        dbPath: restoredPath,
        factory: databaseFactoryFfi,
      );
      final restoredDb = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: restoredPath,
      );
      addTearDown(() async => restoredDb.close());
      final restoredCustomer =
          await customers.getById(restoredDb, fileCustomer.id);
      expect(restoredCustomer!.name, 'أحمد');
      expect(await ledger.balance(restoredDb, fileCustomer.id), 3000);
      final restoredInvoices =
          await invoices.invoicesForCustomer(restoredDb, fileCustomer.id);
      expect(restoredInvoices.length, 1);
      expect(restoredInvoices.single.totalAmountPiasters, 3000);
    });
  });

  group('المواصفات §8 — الحالة 10: إعادة التشغيل', () {
    test('إغلاق قاعدة البيانات وإعادة فتحها لا يفقد أي بيانات',
        () async {
      final temp = await Directory.systemTemp.createTemp('dayn-phase8-');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final fileDbPath = p.join(temp.path, 'dayn.db');

      // الجلسة الأولى: زبونان، فواتير، دفعة، تصحيح، فاتورة ملغاة.
      var fileDb = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: fileDbPath,
      );
      final dbFuture = Future.value(fileDb);
      final settings = SqfliteSettingsRepository();
      final fileAddPurchase = AddPurchaseUseCase(
        dbFuture: dbFuture,
        customers: customers,
        invoices: invoices,
        ledger: ledger,
        products: products,
        settings: settings,
      );
      final filePayment = RecordPaymentUseCase(
        dbFuture: dbFuture,
        customers: customers,
        payments: payments,
        ledger: ledger,
      );
      final fileCorrection = RecordCorrectionUseCase(
        dbFuture: dbFuture,
        customers: customers,
        ledger: ledger,
      );
      final fileVoid = VoidInvoiceUseCase(
        dbFuture: dbFuture,
        invoices: invoices,
        ledger: ledger,
      );

      final ahmed = await customers.create(fileDb, name: 'أحمد');
      final mohamed = await customers.create(
        fileDb,
        name: 'محمد',
        phone: '0900000000',
      );
      await fileAddPurchase(
        AddPurchaseInput(
          customerId: ahmed.id,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '1.5',
              unitPricePiasters: 2000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      await filePayment(
        RecordPaymentInput(
          customerId: ahmed.id,
          amountPiasters: 1000,
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      await fileCorrection(
        customerId: ahmed.id,
        amountPiasters: -500,
        note: 'خصم',
        occurredAt: DateTime(2026, 11, 28),
      );
      final wrong = await fileAddPurchase(
        AddPurchaseInput(
          customerId: mohamed.id,
          items: const [
            InvoiceItemInput(
              productName: 'علبة صلصة',
              unit: 'علبة',
              quantityText: '1',
              unitPricePiasters: 1000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      await fileVoid(wrong.id, reason: 'فاتورة خاطئة');

      // الرصيد قبل الإغلاق: أحمد 3000 − 1000 − 500 = 1500، محمد 0.
      expect(await ledger.balance(fileDb, ahmed.id), 1500);
      expect(await ledger.balance(fileDb, mohamed.id), 0);
      expect(File(fileDbPath).existsSync(), isTrue);

      // «إعادة تشغيل التطبيق»: إغلاق كامل ثم فتح الملف نفسه.
      await fileDb.close();
      fileDb = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: fileDbPath,
      );
      addTearDown(() async => fileDb.close());

      // كل البيانات سليمة بعد إعادة الفتح.
      final ahmedAfter = await customers.getById(fileDb, ahmed.id);
      expect(ahmedAfter!.name, 'أحمد');
      final mohamedAfter = await customers.getById(fileDb, mohamed.id);
      expect(mohamedAfter!.name, 'محمد');
      expect(mohamedAfter.phone, '0900000000');
      expect(await ledger.balance(fileDb, ahmed.id), 1500);
      expect(await ledger.balance(fileDb, mohamed.id), 0);
      expect(await ledger.totalOutstanding(fileDb), 1500);
      final ahmedInvoices =
          await invoices.invoicesForCustomer(fileDb, ahmed.id);
      expect(ahmedInvoices.length, 1);
      expect(ahmedInvoices.single.items.single.productName, 'سكر');
      expect(ahmedInvoices.single.items.single.lineTotalPiasters, 3000);
      final ahmedEntries =
          await ledger.entriesForCustomer(fileDb, ahmed.id);
      expect(ahmedEntries.length, 3); // شراء + دفعة + تصحيح.
      final voidedAfter = await invoices.getById(fileDb, wrong.id);
      expect(voidedAfter!.isVoid, isTrue);
      // الإعدادات محفوظة: العملة SDG واللغة ar.
      final currency = await settings.get(fileDb, 'currency');
      expect(currency, 'SDG');
      final language = await settings.get(fileDb, 'language');
      expect(language, 'ar');

      // عدّاد الفواتير استمر: الفاتورة التالية رقم 3 (1 و2 استُخدمتا).
      // ملاحظة: حالات الاستخدام مربوطة بكائن قاعدة البيانات القديم
      // (المغلق)، فتُبنى حالة جديدة على قاعدة البيانات المعاد فتحها.
      final reopenedAddPurchase = AddPurchaseUseCase(
        dbFuture: Future.value(fileDb),
        customers: customers,
        invoices: invoices,
        ledger: ledger,
        products: products,
        settings: settings,
      );
      final next = await reopenedAddPurchase(
        AddPurchaseInput(
          customerId: ahmed.id,
          items: const [
            InvoiceItemInput(
              productName: 'رطل لبن',
              unit: 'رطل',
              quantityText: '1',
              unitPricePiasters: 2000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      );
      expect(next.invoiceNumber, 3);
      expect(await ledger.balance(fileDb, ahmed.id), 3500);
    });
  });

  group('المواصفات §8 — الحالة 12: العرض العربي RTL', () {
    testWidgets('التطبيق عربي RTL: الاتجاه واللغة والنصوص بلا تجاوز',
        (tester) async {
      final widgetDb = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: inMemoryDatabasePath,
      );
      addTearDown(() async => widgetDb.close());
      // زرع زبون مدين عبر runAsync (درس المرحلة 7 §4).
      await tester.runAsync(() async {
        final c = await customers.create(widgetDb, name: 'أحمد');
        final useCase = AddPurchaseUseCase(
          dbFuture: Future.value(widgetDb),
          customers: customers,
          invoices: invoices,
          ledger: ledger,
          products: products,
          settings: SqfliteSettingsRepository(),
        );
        await useCase(
          AddPurchaseInput(
            customerId: c.id,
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
      });

      await tester.pumpWidget(
        DaynApp(
          overrides: [
            databaseProvider.overrideWith((ref) async => widgetDb),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // الاتجاه RTL على مستوى التطبيق كله.
      final directionality =
          tester.widget<Directionality>(find.byType(Directionality).first);
      expect(directionality.textDirection, TextDirection.rtl);
      // اللغة عربية.
      final materialApp =
          tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.locale, const Locale('ar'));
      // نصوص عربية ظاهرة: لوحة التحكم والتبويبات الأربع والزبون المزروع.
      expect(find.text(StringsAr.dashboard), findsWidgets);
      expect(find.text(StringsAr.customers), findsOneWidget);
      expect(find.text(StringsAr.products), findsOneWidget);
      expect(find.text(StringsAr.reports), findsOneWidget);
      expect(find.text('أحمد'), findsWidgets);
      // المبلغ بأرقام غربية وعملة الجنيه السوداني.
      expect(find.textContaining('30'), findsWidgets);
      expect(find.textContaining('ج.س'), findsWidgets);
      // لا أخطاء تجاوز (overflow) أثناء البناء.
      expect(tester.takeException(), isNull);
    });
  });
}
