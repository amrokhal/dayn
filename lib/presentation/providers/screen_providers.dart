import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/customer.dart';
import '../../domain/entities/invoice.dart';
import '../../domain/entities/ledger_entry.dart';
import '../../domain/entities/payment.dart';
import '../../domain/entities/product.dart';
import 'providers.dart';

/// مزودات شاشات المرحلة 3.
///
/// القاعدة: كل مزود يقرأ قاعدة البيانات عبر [databaseProvider] (حتى تعمل
/// تجاوزات الاختبار)، ويعيد القراءة عند زيادة [refreshTickProvider]
/// بعد كل كتابة ناجحة.

/// يُزاد بعد كل كتابة ناجحة لإعادة تحميل الشاشات من قاعدة البيانات.
final refreshTickProvider = StateProvider<int>((ref) => 0);

/// يُستدعى بعد كل كتابة ناجحة.
void bumpRefreshTick(WidgetRef ref) {
  ref.read(refreshTickProvider.notifier).state++;
}

/// زبون مع رصيده الحالي بالقروش (محسوب دائمًا من دفتر القيود).
class CustomerWithBalance {
  final Customer customer;
  final int balancePiasters;

  const CustomerWithBalance({
    required this.customer,
    required this.balancePiasters,
  });
}

/// قيد دفتر مع اسم الزبون (للوحة التحكم).
class LedgerEntryWithCustomer {
  final LedgerEntry entry;
  final String customerName;

  const LedgerEntryWithCustomer({
    required this.entry,
    required this.customerName,
  });
}

class DashboardData {
  final int totalOutstandingPiasters;
  final int totalPaymentsPiasters;
  final int debtorCount;
  final List<CustomerWithBalance> topDebtors;
  final List<LedgerEntryWithCustomer> recentEntries;

  const DashboardData({
    required this.totalOutstandingPiasters,
    required this.totalPaymentsPiasters,
    required this.debtorCount,
    required this.topDebtors,
    required this.recentEntries,
  });
}

class CustomerDetailData {
  final Customer customer;
  final int balancePiasters;
  final List<Invoice> invoices;
  final List<Payment> payments;
  final List<LedgerEntry> ledgerEntries;

  const CustomerDetailData({
    required this.customer,
    required this.balancePiasters,
    required this.invoices,
    required this.payments,
    required this.ledgerEntries,
  });
}

class ReportsData {
  final int totalOutstandingPiasters;
  final int totalPaymentsPiasters;
  final int debtorCount;
  final List<CustomerWithBalance> debtors;
  final int monthPurchasesPiasters;
  final int monthPaymentsPiasters;
  final int todayPurchasesPiasters;
  final int todayPaymentsPiasters;

  const ReportsData({
    required this.totalOutstandingPiasters,
    required this.totalPaymentsPiasters,
    required this.debtorCount,
    required this.debtors,
    required this.monthPurchasesPiasters,
    required this.monthPaymentsPiasters,
    required this.todayPurchasesPiasters,
    required this.todayPaymentsPiasters,
  });
}

Future<List<CustomerWithBalance>> _customersWithBalances(
  Ref ref, {
  String? search,
  bool includeArchived = false,
}) async {
  final db = await ref.watch(databaseProvider.future);
  final customersRepo = ref.watch(customerRepositoryProvider);
  final ledgerRepo = ref.watch(ledgerRepositoryProvider);
  final customers = await customersRepo.list(
    db,
    search: search,
    includeArchived: includeArchived,
  );
  // الأرصدة في استعلام تجميعي واحد (المرحلة 9) — كان استعلام رصيد
  // منفصل لكل زبون (N+1): 500 زبون = 500 استعلام عند كل تحميل.
  final balances = await ledgerRepo.allBalances(db);
  return customers
      .map(
        (customer) => CustomerWithBalance(
          customer: customer,
          balancePiasters: balances[customer.id] ?? 0,
        ),
      )
      .toList();
}

final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  ref.watch(refreshTickProvider);
  final db = await ref.watch(databaseProvider.future);
  final ledgerRepo = ref.watch(ledgerRepositoryProvider);

  final totalOutstanding = await ledgerRepo.totalOutstanding(db);
  final totalPayments = await ledgerRepo.totalPayments(db);
  final debtorCount = await ledgerRepo.debtorCount(db);

  final withBalances = await _customersWithBalances(ref);
  final debtors = withBalances.where((c) => c.balancePiasters > 0).toList()
    ..sort((a, b) => b.balancePiasters.compareTo(a.balancePiasters));
  final topDebtors = debtors.take(5).toList();

  // آخر المعاملات من كل الزبائن — استعلام واحد بـ JOIN (المرحلة 9).
  // كان استعلامًا (حتى 20 قيدًا) لكل زبون ثم فرزًا في الذاكرة:
  // 500 زبون = 500 استعلام وما يصل إلى 10,000 صف لعرض 10 فقط.
  final recentEntries = (await ledgerRepo.recentEntries(db, limit: 10))
      .map(
        (e) => LedgerEntryWithCustomer(
          entry: e.entry,
          customerName: e.customerName,
        ),
      )
      .toList();

  return DashboardData(
    totalOutstandingPiasters: totalOutstanding,
    totalPaymentsPiasters: totalPayments,
    debtorCount: debtorCount,
    topDebtors: topDebtors,
    recentEntries: recentEntries,
  );
});

/// الزبائن النشطون (بحث بالاسم). الترتيب الافتراضي بالاسم؛
/// الترتيب بالرصيد يتم في الشاشة نفسها.
final customersProvider =
    FutureProvider.family<List<CustomerWithBalance>, String>(
  (ref, searchQuery) async {
    ref.watch(refreshTickProvider);
    return _customersWithBalances(ref, search: searchQuery);
  },
);

/// الزبائن المؤرشفون فقط.
final archivedCustomersProvider =
    FutureProvider<List<CustomerWithBalance>>((ref) async {
  ref.watch(refreshTickProvider);
  final all = await _customersWithBalances(ref, includeArchived: true);
  return all.where((c) => c.customer.isArchived).toList();
});

final customerDetailProvider =
    FutureProvider.family<CustomerDetailData, String>(
  (ref, customerId) async {
    ref.watch(refreshTickProvider);
    final db = await ref.watch(databaseProvider.future);
    final customersRepo = ref.watch(customerRepositoryProvider);
    final ledgerRepo = ref.watch(ledgerRepositoryProvider);
    final invoicesRepo = ref.watch(invoiceRepositoryProvider);
    final paymentsRepo = ref.watch(paymentRepositoryProvider);

    final customer = await customersRepo.getById(db, customerId);
    if (customer == null) {
      throw StateError('الزبون غير موجود');
    }
    final balance = await ledgerRepo.balance(db, customerId);
    // invoicesForCustomer ترجع الأصناف مع كل فاتورة.
    final invoices =
        await invoicesRepo.invoicesForCustomer(db, customerId);
    final payments =
        await paymentsRepo.paymentsForCustomer(db, customerId);
    final entries =
        await ledgerRepo.entriesForCustomer(db, customerId, limit: 100);

    return CustomerDetailData(
      customer: customer,
      balancePiasters: balance,
      invoices: invoices,
      payments: payments,
      ledgerEntries: entries,
    );
  },
);

final productsProvider = FutureProvider<List<Product>>((ref) async {
  ref.watch(refreshTickProvider);
  final db = await ref.watch(databaseProvider.future);
  final productsRepo = ref.watch(productRepositoryProvider);
  final products = await productsRepo.listAll(db);
  products.sort(
    (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
  );
  return products;
});

final reportsProvider = FutureProvider<ReportsData>((ref) async {
  ref.watch(refreshTickProvider);
  final db = await ref.watch(databaseProvider.future);
  final ledgerRepo = ref.watch(ledgerRepositoryProvider);

  final totalOutstanding = await ledgerRepo.totalOutstanding(db);
  final totalPayments = await ledgerRepo.totalPayments(db);
  final debtorCount = await ledgerRepo.debtorCount(db);

  final withBalances = await _customersWithBalances(ref);
  final debtors = withBalances.where((c) => c.balancePiasters > 0).toList()
    ..sort((a, b) => b.balancePiasters.compareTo(a.balancePiasters));

  // مجاميع الشهر واليوم — استعلام تجميعي واحد (المرحلة 9).
  // كان حلقة تجلب (حتى 100 قيد) لكل زبون: 500 زبون = 500 استعلام،
  // وزبون بأكثر من 100 قيد في الشهر كانت مجاميعه ناقصة بصمت.
  // تُحسب المشتريات من قيود 'purchase' والدفعات من قيود 'payment' فقط؛
  // قيود العكس والتصحيح لا تُحسب هنا لأنها تصحح فترات سابقة.
  final now = DateTime.now();
  final sums = await ledgerRepo.periodSums(
    db,
    monthStart: DateTime(now.year, now.month, 1),
    dayStart: DateTime(now.year, now.month, now.day),
  );

  return ReportsData(
    totalOutstandingPiasters: totalOutstanding,
    totalPaymentsPiasters: totalPayments,
    debtorCount: debtorCount,
    debtors: debtors,
    monthPurchasesPiasters: sums.monthPurchasesPiasters,
    monthPaymentsPiasters: sums.monthPaymentsPiasters,
    todayPurchasesPiasters: sums.todayPurchasesPiasters,
    todayPaymentsPiasters: sums.todayPaymentsPiasters,
  );
});

/// نص البحث في شاشة الزبائن — يشاركه بحث لوحة التحكم.
/// لوحة التحكم تضبطه ثم تنتقل لتبويب الزبائن.
final customersSearchQueryProvider = StateProvider<String>((ref) => '');
