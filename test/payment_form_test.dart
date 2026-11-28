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
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;
  late String customerId;
  late SqfliteLedgerRepository ledger;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    final customers = SqfliteCustomerRepository();
    ledger = SqfliteLedgerRepository();
    await db.transaction((txn) async {
      final customer = await customers.create(txn, name: 'أحمد');
      customerId = customer.id;
    });
    // دين 5000 قرش (50 جنيهًا) عبر حالة الاستخدام الحقيقية.
    final addPurchase = AddPurchaseUseCase(
      dbFuture: Future.value(db),
      customers: customers,
      invoices: SqfliteInvoiceRepository(),
      ledger: ledger,
      products: SqfliteProductRepository(),
      settings: SqfliteSettingsRepository(),
    );
    await addPurchase(
      AddPurchaseInput(
        customerId: customerId,
        items: const [
          InvoiceItemInput(
            productName: 'سكر',
            unit: 'كجم',
            quantityText: '1',
            unitPricePiasters: 5000,
          ),
        ],
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    expect(await ledger.balance(db, customerId), 5000);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> openRecordPaymentScreen(WidgetTester tester) async {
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
    await tester.tap(find.text(StringsAr.recordPaymentButton));
    await tester.pumpAndSettle();
    expect(find.text(StringsAr.recordPayment), findsOneWidget);
  }

  Future<void> openCustomerDetail(WidgetTester tester) async {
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
    expect(find.text(StringsAr.customerDetails), findsOneWidget);
  }

  testWidgets('دفعة تتجاوز الدين تُرفض ولا يُحفظ شيء ثم دفعة صحيحة تنجح',
      (tester) async {
    await openRecordPaymentScreen(tester);

    // 60 جنيهًا = 6000 قرش > الدين 5000 قرش.
    await tester.enterText(
      find.byKey(const ValueKey('payment-amount')),
      '60',
    );
    await tester.tap(find.text(StringsAr.save));
    await tester.pumpAndSettle();

    expect(
      find.text(StringsAr.errorPaymentExceedsBalance),
      findsOneWidget,
    );
    // لم يُحفظ شيء: الرصيد ما زال 5000 قرش.
    expect(await ledger.balance(db, customerId), 5000);

    // دفعة صحيحة: 20 جنيهًا.
    await tester.enterText(
      find.byKey(const ValueKey('payment-amount')),
      '20',
    );
    await tester.tap(find.text(StringsAr.save));
    await tester.pumpAndSettle();

    expect(find.text(StringsAr.paymentSaved), findsOneWidget);
    expect(await ledger.balance(db, customerId), 3000);
  });

  testWidgets('زر دفع كامل يملأ الرصيد ويسدّد الدين كاملًا', (tester) async {
    await openRecordPaymentScreen(tester);

    await tester.tap(find.text(StringsAr.payFull));
    await tester.pumpAndSettle();

    // مبلغ الدفعة امتلأ بالرصيد كاملًا: 50 جنيهًا.
    final amountField = tester.widget<TextField>(
      find.byKey(const ValueKey('payment-amount')),
    );
    expect(amountField.controller?.text, '50');

    await tester.tap(find.text(StringsAr.save));
    await tester.pumpAndSettle();

    expect(find.text(StringsAr.paymentSaved), findsOneWidget);
    expect(await ledger.balance(db, customerId), 0);
  });

  testWidgets('السجل يعرض الفاتورة والدفعة بترتيب زمني والرصيد محدّث',
      (tester) async {
    // دفعة 20 جنيهًا بتاريخ 2026-11-29 — أحدث من فاتورة setUp (2026-11-28).
    final recordPayment = RecordPaymentUseCase(
      dbFuture: Future.value(db),
      customers: SqfliteCustomerRepository(),
      payments: SqflitePaymentRepository(),
      ledger: ledger,
    );
    await recordPayment(
      RecordPaymentInput(
        customerId: customerId,
        amountPiasters: 2000,
        occurredAt: DateTime(2026, 11, 29),
      ),
    );
    expect(await ledger.balance(db, customerId), 3000);

    await openCustomerDetail(tester);

    // الرصيد المعروض 30 ج.س بعد الدفعة.
    expect(find.textContaining('30 ج.س'), findsWidgets);
    // السجل يحوي الفاتورة والدفعة.
    expect(find.text('فاتورة 1'), findsOneWidget);
    expect(find.text(StringsAr.payment), findsOneWidget);

    // الأحدث أولًا: الدفعة (2026-11-29) فوق الفاتورة (2026-11-28).
    final paymentY =
        tester.getTopLeft(find.text(StringsAr.payment)).dy;
    final invoiceY = tester.getTopLeft(find.text('فاتورة 1')).dy;
    expect(paymentY, lessThan(invoiceY));
  });
}
