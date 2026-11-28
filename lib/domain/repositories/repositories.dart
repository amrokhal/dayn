import 'package:sqflite/sqflite.dart';

import '../entities/customer.dart';
import '../entities/invoice.dart';
import '../entities/ledger_entry.dart';
import '../entities/payment.dart';
import '../entities/product.dart';

/// واجهات المستودعات (طبقة المجال).
///
/// كل الطرق تستقبل [DatabaseExecutor] (قاعدة بيانات أو معاملة) حتى تُنفَّذ
/// العمليات المالية داخل معاملة واحدة (قواعد F-01 / F-02).
/// طبقة المجال لا تعرف شيئًا عن sqflite إلا هذا النوع المجرد للمنفّذ.

abstract class CustomerRepository {
  Future<Customer> create(
    DatabaseExecutor db, {
    required String name,
    String? phone,
    String? notes,
  });

  Future<Customer?> getById(DatabaseExecutor db, String id);

  /// الزبائن النشطون افتراضيًا؛ [includeArchived] يشمل المؤرشفين.
  /// [search] يبحث في الاسم (مطابقة جزئية).
  Future<List<Customer>> list(
    DatabaseExecutor db, {
    String? search,
    bool includeArchived = false,
  });

  Future<void> update(DatabaseExecutor db, Customer customer);

  Future<void> archive(DatabaseExecutor db, String id);

  Future<void> unarchive(DatabaseExecutor db, String id);
}

abstract class ProductRepository {
  /// إدراج أو تحديث ذاكرة المنتج بالاسم (مطابقة غير حساسة لحالة الأحرف).
  /// يُحدَّث السعر الأخير والوحدة الافتراضية.
  Future<Product> upsertByName(
    DatabaseExecutor db, {
    required String name,
    required String unit,
    required int lastUnitPricePiasters,
  });

  Future<Product?> findByName(DatabaseExecutor db, String name);

  /// اقتراحات تبدأ بالنص المكتوب (للإكمال التلقائي في الواجهة).
  Future<List<Product>> suggest(DatabaseExecutor db, String prefix);

  Future<List<Product>> listAll(DatabaseExecutor db);
}

abstract class LedgerRepository {
  Future<void> insert(DatabaseExecutor db, LedgerEntry entry);

  /// الرصيد المستحق للزبون بالقروش — يُحسب دائمًا من الدفتر.
  Future<int> balance(DatabaseExecutor db, String customerId);

  /// أرصدة كل الزبائن في استعلام تجميعي واحد (المرحلة 9).
  /// الزبون بلا قيود لا يظهر في الخريطة (رصيده صفر ضمنيًا).
  /// يُستخدم بدل استعلام رصيد لكل زبون (N+1) في قوائم الزبائن
  /// ولوحة التحكم والتقارير.
  Future<Map<String, int>> allBalances(DatabaseExecutor db);

  /// أحدث قيود الدفتر مع أسماء أصحابها — استعلام واحد بـ JOIN
  /// (المرحلة 9: بدل استعلام لكل زبون ثم فرز في الذاكرة).
  /// الترتيب زمني تنازلي؛ القيود الملغاة `is_void = 1` لا توجد عمليًا
  /// (العكس بقيد عكسي — F-06) لكنها تُستبعد هنا اتساقًا مع الرصيد.
  Future<List<RecentLedgerEntry>> recentEntries(
    DatabaseExecutor db, {
    int limit = 10,
  });

  /// مجاميع المشتريات والدفعات للشهر واليوم — استعلام تجميعي واحد
  /// (المرحلة 9). `monthStart`/`dayStart` بدايتا الشهر واليوم محليًا
  /// (epoch ms). تُحسب المشتريات من قيود 'purchase' والدفعات من
  /// قيود 'payment' فقط، مثل السلوك السابق؛ قيود العكس والتصحيح
  /// لا تُحسب هنا لأنها تصحح فترات سابقة.
  /// يصلح أيضًا خطأً في السلوك السابق: كان يجلب 100 قيد فقط لكل
  /// زبون، فزبون بأكثر من 100 قيد في الشهر كانت مجاميعه ناقصة بصمت.
  Future<PeriodSums> periodSums(
    DatabaseExecutor db, {
    required DateTime monthStart,
    required DateTime dayStart,
  });

  Future<List<LedgerEntry>> entriesForCustomer(
    DatabaseExecutor db,
    String customerId, {
    int limit = 100,
    int offset = 0,
  });

  /// القيد الأصلي المرتبط بمصدر (فاتورة/دفعة) — للعكس.
  Future<LedgerEntry?> getBySource(
    DatabaseExecutor db,
    String sourceType,
    String sourceId,
  );

  /// إجمالي الديون المستحقة على كل الزبائن (للوحة التحكم).
  Future<int> totalOutstanding(DatabaseExecutor db);

  /// إجمالي المدفوعات (للوحة التحكم).
  Future<int> totalPayments(DatabaseExecutor db);

  /// عدد الزبائن الذين عليهم دين (رصيد > 0).
  Future<int> debtorCount(DatabaseExecutor db);
}

abstract class InvoiceRepository {
  Future<void> insert(DatabaseExecutor db, Invoice invoice);

  Future<void> insertItems(
    DatabaseExecutor db,
    String invoiceId,
    List<InvoiceItem> items,
  );

  Future<Invoice?> getById(DatabaseExecutor db, String id);

  Future<Invoice?> getByIdempotencyKey(DatabaseExecutor db, String key);

  Future<List<InvoiceItem>> itemsForInvoice(
    DatabaseExecutor db,
    String invoiceId,
  );

  /// أصناف عدة فواتير في استعلام واحد (`IN (...)`) — مجمّعة برقم الفاتورة
  /// (المرحلة 9: بدل استعلام لكل فاتورة في `invoicesForCustomer`).
  Future<Map<String, List<InvoiceItem>>> itemsForInvoices(
    DatabaseExecutor db,
    List<String> invoiceIds,
  );

  Future<List<Invoice>> invoicesForCustomer(
    DatabaseExecutor db,
    String customerId, {
    int limit = 100,
    int offset = 0,
  });

  Future<void> markVoid(
    DatabaseExecutor db,
    String id, {
    required String reason,
  });
}

abstract class PaymentRepository {
  Future<void> insert(DatabaseExecutor db, Payment payment);

  Future<Payment?> getById(DatabaseExecutor db, String id);

  Future<Payment?> getByIdempotencyKey(DatabaseExecutor db, String key);

  Future<List<Payment>> paymentsForCustomer(
    DatabaseExecutor db,
    String customerId, {
    int limit = 100,
    int offset = 0,
  });

  Future<void> markVoid(
    DatabaseExecutor db,
    String id, {
    required String reason,
  });
}

abstract class SettingsRepository {
  Future<String?> get(DatabaseExecutor db, String key);

  Future<void> set(DatabaseExecutor db, String key, String value);

  /// العملة — الجنيه السوداني فقط في الإصدار 1.
  Future<String> currency(DatabaseExecutor db);

  /// رقم الفاتورة التالي: يزيد العدّاد داخل المعاملة نفسها (F-08).
  Future<int> nextInvoiceNumber(DatabaseExecutor db);
}
