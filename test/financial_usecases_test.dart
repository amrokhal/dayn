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
import 'package:dayn/domain/usecases/void_payment_usecase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;
  late AddPurchaseUseCase addPurchase;
  late RecordPaymentUseCase recordPayment;
  late VoidInvoiceUseCase voidInvoice;
  late VoidPaymentUseCase voidPayment;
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
    voidPayment = VoidPaymentUseCase(
      dbFuture: dbFuture,
      payments: payments,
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

  Future<String> createCustomer({String name = 'أحمد'}) async {
    final customer = await customers.create(db, name: name);
    return customer.id;
  }

  test('مثال §3.4: 1.5 كجم سكر بسعر 2000 قرش = 3000 قرش', () async {
    final customerId = await createCustomer();
    final invoice = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    expect(invoice.totalAmountPiasters, 3000);
    expect(invoice.invoiceNumber, 1);
    expect(invoice.items.single.lineTotalPiasters, 3000);
    expect(invoice.items.single.productName, 'سكر');
    expect(await ledger.balance(db, customerId), 3000);
  });

  test('أمثلة §3.4: دفعة جزئية ثم دفعة كاملة تصل بالرصيد إلى صفر', () async {
    final customerId = await createCustomer();
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    // الرصيد 5000 بعد فاتورة ثانية (2000 قرش).
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
          InvoiceItemInput(
            productName: 'علبة صلصة',
            unit: 'علبة',
            quantityText: '2',
            unitPricePiasters: 1000,
          ),
        ],
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(await ledger.balance(db, customerId), 5000);

    await recordPayment(
      RecordPaymentInput(
        customerId: customerId,
        amountPiasters: 2000,
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(await ledger.balance(db, customerId), 3000);

    await recordPayment(
      RecordPaymentInput(
        customerId: customerId,
        amountPiasters: 3000,
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(await ledger.balance(db, customerId), 0);
  });

  test('دفعة تتجاوز الرصيد مرفوضة (F-04)', () async {
    final customerId = await createCustomer();
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
          InvoiceItemInput(
            productName: 'رطل لبن',
            unit: 'رطل',
            quantityText: '1',
            unitPricePiasters: 3000,
          ),
        ],
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(
      () => recordPayment(
        RecordPaymentInput(
          customerId: customerId,
          amountPiasters: 3001,
          occurredAt: DateTime(2026, 11, 28),
        ),
      ),
      throwsA(isA<InsufficientBalanceException>()),
    );
    // الرصيد لم يتغير بعد الرفض.
    expect(await ledger.balance(db, customerId), 3000);
  });

  test('فاتورة متعددة الأصناف: الإجمالي = مجموع السطور (F-03)', () async {
    final customerId = await createCustomer();
    final invoice = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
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
        ],
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    // 3000 + 1500 = 4500 قرش.
    expect(invoice.totalAmountPiasters, 4500);
    expect(await ledger.balance(db, customerId), 4500);
  });

  test('عدم التكرار: نفس مفتاح الفاتورة يُرجع الفاتورة الموجودة (F-07)',
      () async {
    final customerId = await createCustomer();
    const key = 'idem-key-1';
    final first = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
          InvoiceItemInput(
            productName: 'سكر',
            unit: 'كجم',
            quantityText: '1',
            unitPricePiasters: 2000,
          ),
        ],
        occurredAt: DateTime(2026, 11, 28),
        idempotencyKey: key,
      ),
    );
    final second = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
          InvoiceItemInput(
            productName: 'سكر',
            unit: 'كجم',
            quantityText: '1',
            unitPricePiasters: 2000,
          ),
        ],
        occurredAt: DateTime(2026, 11, 28),
        idempotencyKey: key,
      ),
    );
    expect(second.id, first.id);
    expect(second.invoiceNumber, first.invoiceNumber);
    // الرصيد لم يتضاعف.
    expect(await ledger.balance(db, customerId), 2000);
    // فاتورة واحدة فقط في قاعدة البيانات.
    final all = await invoices.invoicesForCustomer(db, customerId);
    expect(all.length, 1);
  });

  test('عدم التكرار للدفعات (F-07)', () async {
    final customerId = await createCustomer();
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    const key = 'pay-key-1';
    final first = await recordPayment(
      RecordPaymentInput(
        customerId: customerId,
        amountPiasters: 1000,
        occurredAt: DateTime(2026, 11, 28),
        idempotencyKey: key,
      ),
    );
    final second = await recordPayment(
      RecordPaymentInput(
        customerId: customerId,
        amountPiasters: 1000,
        occurredAt: DateTime(2026, 11, 28),
        idempotencyKey: key,
      ),
    );
    expect(second.id, first.id);
    expect(await ledger.balance(db, customerId), 2000);
  });

  test('إلغاء فاتورة يعيد الرصيد إلى صفر ويُبقي السجلات (F-05/F-06)',
      () async {
    final customerId = await createCustomer();
    final invoice = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    expect(await ledger.balance(db, customerId), 3000);

    final voided = await voidInvoice(invoice.id, reason: 'فاتورة خاطئة');
    expect(voided.isVoid, isTrue);
    expect(await ledger.balance(db, customerId), 0);

    // الفاتورة وأصنافها وقيدها الأصلي ما زالت موجودة.
    final stored = await invoices.getById(db, invoice.id);
    expect(stored, isNotNull);
    expect(stored!.isVoid, isTrue);
    expect(stored.items.length, 1);
    final entries = await ledger.entriesForCustomer(db, customerId);
    // قيد الشراء الأصلي + قيد العكس.
    expect(entries.length, 2);
    expect(
      entries.where((e) => e.entryType == 'reversal').single.amountPiasters,
      -3000,
    );
    // الإلغاء مرة ثانية لا يغيّر شيئًا.
    await voidInvoice(invoice.id, reason: 'تكرار');
    expect(await ledger.balance(db, customerId), 0);
  });

  test('إلغاء دفعة يعيد الدين كما كان (F-05/F-06)', () async {
    final customerId = await createCustomer();
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    final payment = await recordPayment(
      RecordPaymentInput(
        customerId: customerId,
        amountPiasters: 1000,
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(await ledger.balance(db, customerId), 2000);
    await voidPayment(payment.id, reason: 'دفعة سُجلت بالخطأ');
    expect(await ledger.balance(db, customerId), 3000);
    final stored = await payments.getById(db, payment.id);
    expect(stored!.isVoid, isTrue);
  });

  test('قيد تصحيح موثّق يعدّل الرصيد دون مسّ السجلات', () async {
    final customerId = await createCustomer();
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    await recordCorrection(
      customerId: customerId,
      amountPiasters: -500,
      note: 'خصم متفق عليه',
      occurredAt: DateTime(2026, 11, 28),
    );
    expect(await ledger.balance(db, customerId), 2500);
    // تصحيح بمبلغ صفر مرفوض.
    expect(
      () => recordCorrection(
        customerId: customerId,
        amountPiasters: 0,
        note: 'بلا أثر',
        occurredAt: DateTime(2026, 11, 28),
      ),
      throwsA(isA<InvalidInputException>()),
    );
  });

  test('السعر التاريخي محفوظ: تغيير سعر المنتج لا يغيّر الفواتير', () async {
    final customerId = await createCustomer();
    final invoice = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    // تغيير السعر الأخير للمنتج في الذاكرة.
    await products.upsertByName(
      db,
      name: 'سكر',
      unit: 'كجم',
      lastUnitPricePiasters: 5000,
    );
    final stored = await invoices.getById(db, invoice.id);
    expect(stored!.items.single.unitPricePiasters, 2000);
    expect(stored.items.single.lineTotalPiasters, 2000);
    // ذاكرة المنتجات نفسها تحدثت.
    final product = await products.findByName(db, 'سكر');
    expect(product!.lastUnitPricePiasters, 5000);
  });

  test('الزبون المؤرشف لا يقبل فواتير أو دفعات', () async {
    final customerId = await createCustomer();
    await customers.archive(db, customerId);
    expect(
      () => addPurchase(
        AddPurchaseInput(
          customerId: customerId,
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
      ),
      throwsA(isA<CustomerArchivedException>()),
    );
    expect(
      () => recordPayment(
        RecordPaymentInput(
          customerId: customerId,
          amountPiasters: 100,
          occurredAt: DateTime(2026, 11, 28),
        ),
      ),
      throwsA(isA<CustomerArchivedException>()),
    );
  });

  test('إدخالات غير صالحة تُرفض قبل أي كتابة', () async {
    final customerId = await createCustomer();
    // فاتورة بلا أصناف.
    expect(
      () => addPurchase(
        AddPurchaseInput(
          customerId: customerId,
          items: const [],
          occurredAt: DateTime(2026, 11, 28),
        ),
      ),
      throwsA(isA<InvalidInputException>()),
    );
    // كمية صفر.
    expect(
      () => addPurchase(
        AddPurchaseInput(
          customerId: customerId,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '0',
              unitPricePiasters: 1000,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      ),
      throwsA(isA<InvalidInputException>()),
    );
    // سعر سالب.
    expect(
      () => addPurchase(
        AddPurchaseInput(
          customerId: customerId,
          items: const [
            InvoiceItemInput(
              productName: 'سكر',
              unit: 'كجم',
              quantityText: '1',
              unitPricePiasters: -5,
            ),
          ],
          occurredAt: DateTime(2026, 11, 28),
        ),
      ),
      throwsA(isA<InvalidInputException>()),
    );
    // دفعة صفر.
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
    // لم يُكتب شيء: لا فواتير ولا قيود.
    expect(await invoices.invoicesForCustomer(db, customerId), isEmpty);
    expect(await ledger.entriesForCustomer(db, customerId), isEmpty);
  });

  test('أرقام الفواتير متسلسلة بلا فجوات (F-08)', () async {
    final customerId = await createCustomer();
    final first = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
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
    final second = await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
          InvoiceItemInput(
            productName: 'علبة صلصة',
            unit: 'علبة',
            quantityText: '1',
            unitPricePiasters: 500,
          ),
        ],
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(first.invoiceNumber, 1);
    expect(second.invoiceNumber, 2);
  });

  test('ملخص لوحة التحكم: إجمالي الديون وعدد المدينين', () async {
    final c1 = await createCustomer(name: 'أحمد');
    final c2 = await createCustomer(name: 'محمد');
    await addPurchase(
      AddPurchaseInput(
        customerId: c1,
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
    await addPurchase(
      AddPurchaseInput(
        customerId: c2,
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
    expect(await ledger.totalOutstanding(db), 5000);
    expect(await ledger.debtorCount(db), 2);
    expect(await ledger.totalPayments(db), 0);
    await recordPayment(
      RecordPaymentInput(
        customerId: c2,
        amountPiasters: 2000,
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(await ledger.totalOutstanding(db), 3000);
    expect(await ledger.debtorCount(db), 1);
    expect(await ledger.totalPayments(db), 2000);
  });
}
