import 'package:dayn/core/database/app_database.dart';
import 'package:dayn/core/errors.dart';
import 'package:dayn/core/money.dart';
import 'package:dayn/core/quantity.dart';
import 'package:dayn/data/repositories/customer_repository_impl.dart';
import 'package:dayn/data/repositories/invoice_repository_impl.dart';
import 'package:dayn/data/repositories/ledger_repository_impl.dart';
import 'package:dayn/data/repositories/product_repository_impl.dart';
import 'package:dayn/data/repositories/settings_repository_impl.dart';
import 'package:dayn/domain/entities/invoice.dart';
import 'package:dayn/domain/usecases/add_purchase_usecase.dart';
import 'package:dayn/presentation/providers/providers.dart';
import 'package:dayn/presentation/providers/screen_providers.dart';
import 'package:dayn/presentation/widgets/common.dart';
import 'package:dayn/services/pdf_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

/// المرحلة 9 — الأداء والأمان.
///
/// الأداء: زرع واقعي (500 زبون / 2147 قيدًا) وقياس تحميل لوحة التحكم
/// والتقارير وقائمة الزبائن بعد إصلاحات N+1، مع مقارنة قبل/بعد لطريقة
/// الأرصدة. الأمان: حدود الأرقام (فيض)، هروب LIKE، حدود أطوال النصوص،
/// وتأكيد غياب PIN واسم الدكان.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  const uuid = Uuid();

  late Database db;
  late SqfliteCustomerRepository customers;
  late SqfliteLedgerRepository ledger;
  late SqfliteInvoiceRepository invoices;
  late SqfliteProductRepository products;
  late AddPurchaseUseCase addPurchase;

  /// كل القيود المزروعة (لحساب القيم المتوقعة برمجيًا بدل تثبيت تواريخ).
  final seededEntries = <({String type, int amount, DateTime at})>[];
  var customerIds = <String>[];

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    customers = SqfliteCustomerRepository();
    ledger = SqfliteLedgerRepository();
    invoices = SqfliteInvoiceRepository();
    products = SqfliteProductRepository();
    final settings = SqfliteSettingsRepository();
    addPurchase = AddPurchaseUseCase(
      dbFuture: Future.value(db),
      customers: customers,
      invoices: invoices,
      ledger: ledger,
      products: products,
      settings: settings,
    );
    seededEntries.clear();
    customerIds = [];
  });

  tearDown(() async {
    await db.close();
  });

  /// زرع 500 زبون و2147 قيدًا في دفعة واحدة:
  /// - الزبون 0: 150 عملية شراء اليوم (100 قرش) + دفعة اليوم (5000 قرش).
  /// - الزبون 1..99: 4 مشتريات لكل زبون هذا الشهر (1000 قرش).
  /// - الزبون 100..499: 4 مشتريات لكل زبون الشهر الماضي (500 قرش).
  Future<void> seedLargeDataset() async {
    final now = DateTime.now();
    final monthDay = DateTime(now.year, now.month, 1, 12);
    final lastMonth = DateTime(now.year, now.month - 1, 15, 12);
    final batch = db.batch();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < 500; i++) {
      final id = uuid.v4();
      customerIds.add(id);
      batch.insert('customers', {
        'id': id,
        'name': 'زبون $i',
        'phone': null,
        'notes': null,
        'is_archived': 0,
        'created_at': nowMs,
        'updated_at': nowMs,
      });
    }
    void addEntry(String customerId, String type, int amount, DateTime at) {
      batch.insert('ledger_entries', {
        'id': uuid.v4(),
        'customer_id': customerId,
        'entry_type': type,
        'amount': amount,
        'source_type': type == 'purchase' ? 'invoice' : 'payment',
        'source_id': null,
        'related_entry_id': null,
        'occurred_at': at.millisecondsSinceEpoch,
        'created_at': nowMs,
        'note': null,
        'is_void': 0,
      });
      seededEntries.add((type: type, amount: amount, at: at));
    }

    for (var i = 0; i < 150; i++) {
      addEntry(customerIds[0], 'purchase', 100, now);
    }
    addEntry(customerIds[0], 'payment', -5000, now);
    for (var i = 1; i < 100; i++) {
      for (var j = 0; j < 4; j++) {
        addEntry(customerIds[i], 'purchase', 1000, monthDay);
      }
    }
    for (var i = 100; i < 500; i++) {
      for (var j = 0; j < 4; j++) {
        addEntry(customerIds[i], 'purchase', 500, lastMonth);
      }
    }
    await batch.commit(noResult: true);
  }

  /// القيم المتوقعة لمجاميع الشهر/اليوم من القيود المزروعة نفسها
  /// (نفس قواعد المزود القديم: سنة/شهر/يوم محليًا).
  ({int monthPurchases, int monthPayments, int todayPurchases,
      int todayPayments}) expectedPeriodSums() {
    final now = DateTime.now();
    var monthPurchases = 0;
    var monthPayments = 0;
    var todayPurchases = 0;
    var todayPayments = 0;
    for (final e in seededEntries) {
      final inMonth =
          e.at.year == now.year && e.at.month == now.month;
      final isToday = inMonth && e.at.day == now.day;
      if (e.type == 'purchase') {
        if (inMonth) monthPurchases += e.amount;
        if (isToday) todayPurchases += e.amount;
      } else if (e.type == 'payment') {
        if (inMonth) monthPayments += -e.amount;
        if (isToday) todayPayments += -e.amount;
      }
    }
    return (
      monthPurchases: monthPurchases,
      monthPayments: monthPayments,
      todayPurchases: todayPurchases,
      todayPayments: todayPayments,
    );
  }

  group('الأداء — بيانات واقعية (500 زبون / 2147 قيدًا)', () {
    test('الأرصدة المجمّعة أسرع من استعلام لكل زبون', () async {
      await seedLargeDataset();

      final swOld = Stopwatch()..start();
      var oldTotal = 0;
      for (final id in customerIds) {
        oldTotal += await ledger.balance(db, id);
      }
      swOld.stop();

      final swNew = Stopwatch()..start();
      final balances = await ledger.allBalances(db);
      swNew.stop();
      final newTotal = balances.values.fold(0, (a, b) => a + b);

      expect(newTotal, oldTotal);
      expect(balances.length, 500);
      expect(balances[customerIds[0]], 150 * 100 - 5000);
      // ignore: avoid_print — قياسات الأداء تُسجَّل في ملاحظات المرحلة.
      print(
        'balances: old N+1 loop ${swOld.elapsedMilliseconds}ms, '
        'new single query ${swNew.elapsedMilliseconds}ms',
      );
      expect(swNew.elapsedMilliseconds, lessThan(swOld.elapsedMilliseconds));
    });

    test('لوحة التحكم والتقارير تحملان بسرعة وبقيم صحيحة', () async {
      await seedLargeDataset();
      final expected = expectedPeriodSums();
      final expectedOutstanding =
          seededEntries.fold(0, (a, e) => a + e.amount);

      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWith((ref) async => db)],
      );
      addTearDown(container.dispose);

      final swDash = Stopwatch()..start();
      final dash = await container.read(dashboardProvider.future);
      swDash.stop();

      final swReports = Stopwatch()..start();
      final reports = await container.read(reportsProvider.future);
      swReports.stop();

      expect(dash.totalOutstandingPiasters, expectedOutstanding);
      expect(dash.debtorCount, 500);
      expect(dash.recentEntries.length, 10);
      expect(dash.topDebtors.length, 5);
      // أحدث قيد هو دفعة الزبون 0 اليوم (أو شراؤه) — الاسم معه.
      expect(dash.recentEntries.first.customerName, isNotEmpty);
      expect(reports.monthPurchasesPiasters, expected.monthPurchases);
      expect(reports.monthPaymentsPiasters, expected.monthPayments);
      expect(reports.todayPurchasesPiasters, expected.todayPurchases);
      expect(reports.todayPaymentsPiasters, expected.todayPayments);
      // الزبون 0 لديه 150 قيدًا هذا الشهر — كانت تُحسب ناقصة
      // بالحد القديم (100 قيد لكل زبون).
      expect(reports.monthPurchasesPiasters, greaterThanOrEqualTo(15000));

      // ignore: avoid_print — قياسات الأداء تُسجَّل في ملاحظات المرحلة.
      print(
        'dashboard ${swDash.elapsedMilliseconds}ms, '
        'reports ${swReports.elapsedMilliseconds}ms',
      );
      expect(swDash.elapsedMilliseconds, lessThan(5000));
      expect(swReports.elapsedMilliseconds, lessThan(5000));
    });

    test('recentEntries: أحدث 10 قيود مرتبة تنازليًا مع الأسماء', () async {
      await seedLargeDataset();
      final recent = await ledger.recentEntries(db, limit: 10);
      expect(recent.length, 10);
      for (var i = 0; i < recent.length - 1; i++) {
        expect(
          recent[i].entry.occurredAt
                  .compareTo(recent[i + 1].entry.occurredAt) >=
              0,
          isTrue,
        );
      }
      expect(recent.first.customerName, 'زبون 0');
    });

    test('invoicesForCustomer تحمّل الأصناف باستعلام واحد إضافي', () async {
      final customerId =
          (await customers.create(db, name: 'أحمد')).id;
      final ids = <String>[];
      for (var i = 0; i < 3; i++) {
        final invoice = await addPurchase(
          AddPurchaseInput(
            customerId: customerId,
            items: [
              InvoiceItemInput(
                productName: 'سكر',
                unit: 'كجم',
                quantityText: '1',
                unitPricePiasters: 2000,
              ),
              InvoiceItemInput(
                productName: 'شاي',
                unit: 'علبة',
                quantityText: '2',
                unitPricePiasters: 500,
              ),
            ],
            occurredAt: DateTime(2026, 11, 28),
          ),
        );
        ids.add(invoice.id);
      }
      final sw = Stopwatch()..start();
      final found = await invoices.invoicesForCustomer(db, customerId);
      sw.stop();
      expect(found.length, 3);
      for (final invoice in found) {
        expect(invoice.items.length, 2);
        expect(invoice.items.map((i) => i.productName),
            containsAll(['سكر', 'شاي']));
      }
      final byMap = await invoices.itemsForInvoices(db, ids);
      expect(byMap.keys.toSet(), ids.toSet());
      expect(byMap[ids.first]!.length, 2);
      // ignore: avoid_print — قياسات الأداء تُسجَّل في ملاحظات المرحلة.
      print('invoicesForCustomer(3 invoices): ${sw.elapsedMilliseconds}ms');
    });

    test('توليد PDF لكشف كبير (151 قيدًا) يكتمل بسرعة', () async {
      await seedLargeDataset();
      final entries = await ledger.entriesForCustomer(
        db,
        customerIds[0],
        limit: 200,
      );
      expect(entries.length, 151);
      final fonts = await PdfFonts.load();
      final sw = Stopwatch()..start();
      final bytes = await PdfService.customerStatement(
        fonts: fonts,
        customerName: 'زبون 0',
        balancePiasters: 10000,
        totalPurchasesPiasters: 15000,
        totalPaymentsPiasters: 5000,
        entries: entries,
        generatedAt: DateTime.now(),
      );
      sw.stop();
      expect(bytes.lengthInBytes, greaterThan(1000));
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
      // ignore: avoid_print — قياسات الأداء تُسجَّل في ملاحظات المرحلة.
      print('statement PDF (151 rows): ${sw.elapsedMilliseconds}ms');
      expect(sw.elapsedMilliseconds, lessThan(10000));
    });

    test('ملخص PDF مع 500 مدين يكتمل دون تجاوز حد الصفحات', () async {
      await seedLargeDataset();
      final balances = await ledger.allBalances(db);
      final fonts = await PdfFonts.load();
      final debtors = balances.entries
          .map(
            (e) => DebtorSummary(
              name: 'زبون ${customerIds.indexOf(e.key)}',
              balancePiasters: e.value,
            ),
          )
          .toList();
      final sw = Stopwatch()..start();
      final bytes = await PdfService.summaryReport(
        fonts: fonts,
        data: SummaryReportData(
          totalOutstandingPiasters:
              balances.values.fold(0, (a, b) => a + b),
          totalPaymentsPiasters: 5000,
          debtorCount: balances.length,
          debtors: debtors,
          monthPurchasesPiasters: 411000,
          monthPaymentsPiasters: 5000,
          todayPurchasesPiasters: 15000,
          todayPaymentsPiasters: 5000,
        ),
        generatedAt: DateTime.now(),
      );
      sw.stop();
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
      // ignore: avoid_print — قياسات الأداء تُسجَّل في ملاحظات المرحلة.
      print('summary PDF (500 debtors): ${sw.elapsedMilliseconds}ms');
      expect(sw.elapsedMilliseconds, lessThan(10000));
    });
  });

  group('الأمان — حدود الأرقام (فيض)', () {
    test('كمية غير منتهية (1e400) تُرفض بـ FormatException', () {
      expect(
        () => Quantity.fromDecimalString('1e400'),
        throwsFormatException,
      );
      expect(
        () => Quantity.fromDecimalString('999999999999999999999'),
        throwsFormatException,
      );
    });

    test('كمية أكبر من الحد (1,000,000 وحدة) تُرفض', () {
      expect(Quantity.fromDecimalString('1000000').milli, 1000000000);
      expect(
        () => Quantity.fromDecimalString('1000001'),
        throwsFormatException,
      );
    });

    test('lineTotalFor يرمي عند فيض الضرب بدل الالتفاف الصامت', () {
      expect(Quantity.lineTotalFor(1500, 2000), 3000);
      expect(
        () => Quantity.lineTotalFor(1000000000, 10000000000),
        throwsArgumentError,
      );
    });

    test('parsePoundsToPiasters يرفض القيم الضخمة وغير المنتهية', () {
      expect(parsePoundsToPiasters('10'), 1000);
      expect(parsePoundsToPiasters('1e400'), isNull);
      expect(parsePoundsToPiasters('999999999999999999999'), isNull);
    });

    test('Money.fromPounds يرمي عند الفيض بدل الالتفاف', () {
      expect(Money.fromPounds(30).piasters, 3000);
      expect(
        () => Money.fromPounds(92233720368547759),
        throwsArgumentError,
      );
    });

    test('فاتورة بكمية ضخمة تُرفض دون أي كتابة', () async {
      final customerId =
          (await customers.create(db, name: 'أحمد')).id;
      expect(
        () => addPurchase(
          AddPurchaseInput(
            customerId: customerId,
            items: [
              InvoiceItemInput(
                productName: 'سكر',
                unit: 'كجم',
                quantityText: '1e400',
                unitPricePiasters: 2000,
              ),
            ],
            occurredAt: DateTime(2026, 11, 28),
          ),
        ),
        throwsA(isA<InvalidInputException>()),
      );
      final found = await invoices.invoicesForCustomer(db, customerId);
      expect(found, isEmpty);
      expect(await ledger.balance(db, customerId), 0);
    });
  });

  group('الأمان — هروب LIKE وحدود النصوص', () {
    test('البحث عن "%" يطابق فقط الاسم الذي يحتويها حرفيًا', () async {
      await customers.create(db, name: '100% خصم');
      await customers.create(db, name: 'أحمد');
      // قبل إصلاح الهروب كان '%' يطابق كل الزبائن؛ الآن يطابق فقط
      // الاسم الذي يحتوي '%' حرفيًا.
      final foundPercent = await customers.list(db, search: '%');
      expect(foundPercent.length, 1);
      expect(foundPercent.first.name, '100% خصم');
      final found = await customers.list(db, search: '100%');
      expect(found.length, 1);
      expect(found.first.name, '100% خصم');
      expect(await customers.list(db, search: '_'), isEmpty);
    });

    test('اقتراحات المنتجات تهرب "%" أيضًا', () async {
      await products.upsertByName(
        db,
        name: '100% خصم',
        unit: 'قطعة',
        lastUnitPricePiasters: 100,
      );
      await products.upsertByName(
        db,
        name: 'سكر',
        unit: 'كجم',
        lastUnitPricePiasters: 2000,
      );
      expect(await products.suggest(db, '%'), isEmpty);
      final found = await products.suggest(db, '100%');
      expect(found.length, 1);
      expect(found.first.name, '100% خصم');
    });

    test('اسم زبون أطول من 100 حرف يُرفض', () async {
      expect(
        () => customers.create(db, name: 'أ' * 101),
        throwsA(isA<InvalidInputException>()),
      );
      final ok = await customers.create(db, name: 'أ' * 100);
      expect(ok.name.length, 100);
    });

    test('اسم منتج/وحدة أطول من الحد يُرفض في الفاتورة', () async {
      final customerId =
          (await customers.create(db, name: 'أحمد')).id;
      expect(
        () => addPurchase(
          AddPurchaseInput(
            customerId: customerId,
            items: [
              InvoiceItemInput(
                productName: 'س' * 101,
                unit: 'كجم',
                quantityText: '1',
                unitPricePiasters: 100,
              ),
            ],
            occurredAt: DateTime(2026, 11, 28),
          ),
        ),
        throwsA(isA<InvalidInputException>()),
      );
      expect(
        () => addPurchase(
          AddPurchaseInput(
            customerId: customerId,
            items: [
              InvoiceItemInput(
                productName: 'سكر',
                unit: 'و' * 31,
                quantityText: '1',
                unitPricePiasters: 100,
              ),
            ],
            occurredAt: DateTime(2026, 11, 28),
          ),
        ),
        throwsA(isA<InvalidInputException>()),
      );
      expect(
        await invoices.invoicesForCustomer(db, customerId),
        isEmpty,
      );
    });
  });

  group('الأمان — لا PIN ولا اسم دكان', () {
    test('مفاتيح الإعدادات هي العملة واللغة والعدّاد فقط', () async {
      final rows = await db.query('settings', columns: ['key']);
      final keys = rows.map((r) => r['key'] as String).toSet();
      expect(keys, {'currency', 'language', 'invoice_counter'});
      expect(keys.any((k) => k.contains('pin')), isFalse);
      expect(keys.any((k) => k.contains('shop')), isFalse);
    });
  });
}
