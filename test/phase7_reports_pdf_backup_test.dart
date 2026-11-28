import 'dart:io';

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
import 'package:dayn/services/backup_service.dart';
import 'package:dayn/services/pdf_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// اختبارات المرحلة 7: مجاميع التقارير، توليد PDF عربي، النسخ الاحتياطي
/// والاستعادة.
///
/// بيانات الاختبار: أحمد — فاتورة 30 ج.س ثم دفعة 10 ج.س (رصيد 20 ج.س)؛
/// سارة — فاتورة 50 ج.س بلا دفعات (رصيد 50 ج.س).
void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;
  late AddPurchaseUseCase addPurchase;
  late RecordPaymentUseCase recordPayment;
  late SqfliteCustomerRepository customers;
  late SqfliteLedgerRepository ledger;
  late Directory tempDir;

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    final dbFuture = Future.value(db);
    customers = SqfliteCustomerRepository();
    ledger = SqfliteLedgerRepository();
    final invoices = SqfliteInvoiceRepository();
    final payments = SqflitePaymentRepository();
    final products = SqfliteProductRepository();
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
    tempDir = await Directory.systemTemp.createTemp('dayn-phase7-');
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<String> seedAhmed() async {
    final customer = await customers.create(db, name: 'أحمد');
    final now = DateTime.now();
    await addPurchase(
      AddPurchaseInput(
        customerId: customer.id,
        items: const [
          InvoiceItemInput(
            productName: 'سكر',
            unit: 'كجم',
            quantityText: '1.5',
            unitPricePiasters: 2000,
          ),
        ],
        occurredAt: now,
      ),
    );
    await recordPayment(
      RecordPaymentInput(
        customerId: customer.id,
        amountPiasters: 1000,
        occurredAt: now,
      ),
    );
    return customer.id;
  }

  Future<String> seedSara() async {
    final customer = await customers.create(db, name: 'سارة');
    await addPurchase(
      AddPurchaseInput(
        customerId: customer.id,
        items: const [
          InvoiceItemInput(
            productName: 'علبة صلصة',
            unit: 'علبة',
            quantityText: '10',
            unitPricePiasters: 500,
          ),
        ],
        occurredAt: DateTime.now(),
      ),
    );
    return customer.id;
  }

  Future<bool> hasPdftotext() async {
    final result = await Process.run('which', ['pdftotext']);
    return result.exitCode == 0;
  }

  /// نص مستخرج من PDF.
  ///
  /// ملاحظة موثّقة (المرحلة 7): حزمة `pdf` تكتب خريطة ToUnicode
  /// للحروف العربية بصيغ عرض تقديمية منحرفة بضع نقاط شفرة لبعض
  /// الحروف، فلا يمكن مطابقة الكلمات العربية حرفيًا من النص المستخرج.
  /// العرض المرئي للملف سليم تمامًا (فُحص كصورة)، والأرقام والتواريخ
  /// تُستخرج صحيحة. لذلك تتحقق الاختبارات هنا من: الأرقام، والتواريخ،
  /// ووجود حروف عربية (في نطاق صيغ العرض) — لا من كلمات بعينها.
  Future<String> extractText(File pdf) async {
    final result = await Process.run('pdftotext', [pdf.path, '-']);
    expect(result.exitCode, 0);
    return result.stdout as String;
  }

  bool containsArabicScript(String text) {
    return text.codeUnits.any(
      (u) => (u >= 0x0600 && u <= 0x06FF) || (u >= 0xFB50 && u <= 0xFEFF),
    );
  }

  group('مجاميع التقارير (reportsProvider)', () {
    test('الإجماليات والمدينون وملخص اليوم/الشهر من الدفتر', () async {
      final ahmedId = await seedAhmed();
      final saraId = await seedSara();
      expect(ahmedId, isNotEmpty);
      expect(saraId, isNotEmpty);

      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWith((ref) async => db)],
      );
      addTearDown(container.dispose);
      final reports = await container.read(reportsProvider.future);

      expect(reports.totalOutstandingPiasters, 7000);
      expect(reports.totalPaymentsPiasters, 1000);
      expect(reports.debtorCount, 2);
      // المدينون مرتبون تنازليًا: سارة 5000 ثم أحمد 2000.
      expect(reports.debtors.length, 2);
      expect(reports.debtors.first.customer.name, 'سارة');
      expect(reports.debtors.first.balancePiasters, 5000);
      expect(reports.debtors.last.balancePiasters, 2000);
      expect(reports.monthPurchasesPiasters, 8000);
      expect(reports.todayPurchasesPiasters, 8000);
      expect(reports.monthPaymentsPiasters, 1000);
      expect(reports.todayPaymentsPiasters, 1000);
    });
  });

  group('صفوف كشف الحساب (PdfService.statementRows)', () {
    test('ترتيب تصاعدي والرصيد الجاري يتطابق مع الرصيد الحالي', () async {
      final ahmedId = await seedAhmed();
      final entries = await ledger.entriesForCustomer(db, ahmedId);
      final rows = PdfService.statementRows(entries);

      expect(rows.length, 2);
      expect(rows.first.label, 'فاتورة');
      expect(rows.first.amountPiasters, 3000);
      expect(rows.first.runningBalancePiasters, 3000);
      expect(rows.last.label, 'دفعة');
      expect(rows.last.amountPiasters, -1000);
      expect(rows.last.runningBalancePiasters, 2000);

      final balance = await ledger.balance(db, ahmedId);
      expect(rows.last.runningBalancePiasters, balance);
    });
  });

  group('توليد PDF', () {
    test('كشف حساب زبون: ملف PDF صالح ونص عربي قابل للاستخراج',
        () async {
      final ahmedId = await seedAhmed();
      final entries = await ledger.entriesForCustomer(db, ahmedId);
      final fonts = await PdfFonts.load();
      final bytes = await PdfService.customerStatement(
        fonts: fonts,
        customerName: 'أحمد',
        customerPhone: '0912345678',
        balancePiasters: 2000,
        totalPurchasesPiasters: 3000,
        totalPaymentsPiasters: 1000,
        entries: entries,
        generatedAt: DateTime.now(),
      );

      expect(bytes.lengthInBytes, greaterThan(1000));
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');

      if (await hasPdftotext()) {
        final pdfFile = File(p.join(tempDir.path, 'statement.pdf'));
        await pdfFile.writeAsBytes(bytes);
        final text = await extractText(pdfFile);
        expect(containsArabicScript(text), isTrue);
        expect(text, contains('20'));
        expect(text, contains('30'));
        expect(text, contains('10'));
      }
    });

    test('كشف حساب بلا سجل: PDF صالح برسالة عدم وجود سجل', () async {
      final customer = await customers.create(db, name: 'بلا سجل');
      final fonts = await PdfFonts.load();
      final bytes = await PdfService.customerStatement(
        fonts: fonts,
        customerName: customer.name,
        balancePiasters: 0,
        totalPurchasesPiasters: 0,
        totalPaymentsPiasters: 0,
        entries: const [],
        generatedAt: DateTime.now(),
      );

      expect(bytes.lengthInBytes, greaterThan(500));
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
      if (await hasPdftotext()) {
        final pdfFile = File(p.join(tempDir.path, 'empty.pdf'));
        await pdfFile.writeAsBytes(bytes);
        final text = await extractText(pdfFile);
        expect(containsArabicScript(text), isTrue);
        expect(text, contains('0'));
      }
    });

    test('ملخص التقرير: PDF صالح يحوي الإجماليات والمدينين', () async {
      await seedAhmed();
      await seedSara();
      final fonts = await PdfFonts.load();
      final bytes = await PdfService.summaryReport(
        fonts: fonts,
        data: const SummaryReportData(
          totalOutstandingPiasters: 7000,
          totalPaymentsPiasters: 1000,
          debtorCount: 2,
          debtors: [
            DebtorSummary(name: 'سارة', balancePiasters: 5000),
            DebtorSummary(name: 'أحمد', balancePiasters: 2000),
          ],
          monthPurchasesPiasters: 8000,
          monthPaymentsPiasters: 1000,
          todayPurchasesPiasters: 8000,
          todayPaymentsPiasters: 1000,
        ),
        generatedAt: DateTime.now(),
      );

      expect(bytes.lengthInBytes, greaterThan(1000));
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
      if (await hasPdftotext()) {
        final pdfFile = File(p.join(tempDir.path, 'summary.pdf'));
        await pdfFile.writeAsBytes(bytes);
        final text = await extractText(pdfFile);
        expect(containsArabicScript(text), isTrue);
        expect(text, contains('70'));
        expect(text, contains('50'));
        expect(text, contains('80'));
      }
    });
  });

  group('النسخ الاحتياطي والاستعادة', () {
    late String fileDbPath;
    late Database fileDb;

    Future<void> openFileDb() async {
      fileDbPath = p.join(tempDir.path, 'dayn.db');
      fileDb = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: fileDbPath,
      );
    }

    Future<void> seedFileDb() async {
      final repo = SqfliteCustomerRepository();
      await repo.create(fileDb, name: 'أحمد');
    }

    tearDown(() async {
      try {
        await fileDb.close();
      } catch (_) {
        // قد تكون مغلقة أصلًا في اختبار الاستعادة.
      }
    });

    test('اسم ملف النسخة بالصيغة المتوقعة', () {
      expect(
        BackupService.backupFileName(DateTime(2026, 11, 28, 9, 5)),
        'dayn-backup-2026-11-28-0905.db',
      );
    });

    test('تصدير ثم استعادة: البيانات تعود كما كانت', () async {
      await openFileDb();
      await seedFileDb();
      await fileDb.close();

      final backup = await BackupService.exportBackup(
        dbPath: fileDbPath,
        destinationDir: tempDir,
        factory: databaseFactoryFfiNoIsolate,
      );
      expect(backup.path, contains('dayn-backup-'));
      expect(await backup.exists(), isTrue);

      // تعديل الأصل بعد النسخ: زبون إضافي.
      await openFileDb();
      final repo = SqfliteCustomerRepository();
      await repo.create(fileDb, name: 'زبون جديد بعد النسخ');
      final before = await repo.list(fileDb);
      expect(before.length, 2);
      await fileDb.close();

      // الاستعادة تعيد الحالة وقت النسخ.
      await BackupService.restoreBackup(
        backupPath: backup.path,
        dbPath: fileDbPath,
        factory: databaseFactoryFfiNoIsolate,
      );
      await openFileDb();
      final after = await SqfliteCustomerRepository().list(fileDb);
      expect(after.length, 1);
      expect(after.first.name, 'أحمد');
    });

    test('النسخة المصدرة نفسها سليمة وقابلة للفتح', () async {
      await openFileDb();
      await seedFileDb();
      await fileDb.close();

      final backup = await BackupService.exportBackup(
        dbPath: fileDbPath,
        destinationDir: tempDir,
        factory: databaseFactoryFfiNoIsolate,
      );
      final copy = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: backup.path,
      );
      final names = await SqfliteCustomerRepository().list(copy);
      expect(names.map((c) => c.name), ['أحمد']);
      await copy.close();
    });

    test('ملف تالف يُرفض ولا يمسّ قاعدة البيانات الحالية', () async {
      await openFileDb();
      await seedFileDb();
      await fileDb.close();

      final corrupt = File(p.join(tempDir.path, 'corrupt.db'));
      await corrupt.writeAsString('هذا ليس قاعدة بيانات إطلاقًا');

      await expectLater(
        BackupService.validateBackupFile(
          corrupt.path,
          factory: databaseFactoryFfiNoIsolate,
        ),
        throwsA(isA<BackupValidationException>()),
      );
      await expectLater(
        BackupService.restoreBackup(
          backupPath: corrupt.path,
          dbPath: fileDbPath,
          factory: databaseFactoryFfiNoIsolate,
        ),
        throwsA(isA<BackupValidationException>()),
      );

      // الأصل سليم كما هو.
      await openFileDb();
      final names = await SqfliteCustomerRepository().list(fileDb);
      expect(names.map((c) => c.name), ['أحمد']);
    });

    test('ملف فارغ وملف SQLite بلا جداول DAYN يُرفضان', () async {
      final empty = File(p.join(tempDir.path, 'empty.db'));
      await empty.writeAsBytes([]);
      await expectLater(
        BackupService.validateBackupFile(
          empty.path,
          factory: databaseFactoryFfiNoIsolate,
        ),
        throwsA(isA<BackupValidationException>()),
      );

      final wrongDbPath = p.join(tempDir.path, 'wrong.db');
      final wrongDb = await databaseFactoryFfiNoIsolate.openDatabase(
        wrongDbPath,
      );
      await wrongDb.execute('CREATE TABLE other (id INTEGER)');
      await wrongDb.close();
      await expectLater(
        BackupService.validateBackupFile(
          wrongDbPath,
          factory: databaseFactoryFfiNoIsolate,
        ),
        throwsA(isA<BackupValidationException>()),
      );
    });
  });

  group('أزرار التصدير والنسخ في الواجهة', () {
    Future<void> pumpApp(WidgetTester tester) async {
      // سطح اختبار طويل (800×2400) حتى تظهر كل عناصر الشاشة الطويلة
      // (مثل قسم المدينين في التقارير) دون تمرير — نمط موثّق في المرحلة 4.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        DaynApp(
          overrides: [
            databaseProvider.overrideWith((ref) async => db),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('شاشة التقارير تعرض زر تصدير ملخص PDF',
        (tester) async {
      // زرع البيانات داخل runAsync: معاملات قاعدة البيانات تتجمّد
      // داخل منطقة FakeAsync الخاصة بـ testWidgets (انظر phase-7-notes).
      await tester.runAsync(seedAhmed);
      await pumpApp(tester);
      await tester.tap(find.text(StringsAr.reports).first);
      await tester.pumpAndSettle();
      expect(find.text(StringsAr.exportSummaryPdf), findsOneWidget);
      expect(find.text(StringsAr.totalOutstanding), findsOneWidget);
    });

    testWidgets('كشف حساب الزبون يعرض زر تصدير PDF', (tester) async {
      await tester.runAsync(seedAhmed);
      await pumpApp(tester);
      await tester.tap(find.text(StringsAr.reports).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('أحمد').first);
      await tester.pumpAndSettle();
      expect(find.text(StringsAr.customerStatement), findsOneWidget);
      expect(find.text(StringsAr.exportPdf), findsOneWidget);
    });

    testWidgets('شاشة الإعدادات تعرض زري النسخ والاستعادة',
        (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle();
      expect(find.text(StringsAr.backup), findsOneWidget);
      expect(find.text(StringsAr.restore), findsOneWidget);
      expect(find.text(StringsAr.currencyValue), findsOneWidget);
    });
  });
}
