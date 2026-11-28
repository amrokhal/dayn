import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../data/repositories/customer_repository_impl.dart';
import '../../data/repositories/invoice_repository_impl.dart';
import '../../data/repositories/ledger_repository_impl.dart';
import '../../data/repositories/payment_repository_impl.dart';
import '../../data/repositories/product_repository_impl.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../../domain/repositories/repositories.dart';
import '../../domain/usecases/add_purchase_usecase.dart';
import '../../domain/usecases/record_correction_usecase.dart';
import '../../domain/usecases/record_payment_usecase.dart';
import '../../domain/usecases/void_invoice_usecase.dart';
import '../../domain/usecases/void_payment_usecase.dart';

/// قاعدة البيانات — تُفتح مرة واحدة وتُشارك عبر التطبيق.
///
/// القاعدة: لا حالة مالية تُحفظ في الذاكرة كمصدر حقيقة؛ الواجهة تعيد
/// القراءة من قاعدة البيانات بعد كل كتابة (§4.3).
final databaseProvider = FutureProvider<Database>((ref) async {
  return AppDatabase.open();
});

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => SqfliteCustomerRepository(),
);

final productRepositoryProvider = Provider<ProductRepository>(
  (ref) => SqfliteProductRepository(),
);

final ledgerRepositoryProvider = Provider<LedgerRepository>(
  (ref) => SqfliteLedgerRepository(),
);

final invoiceRepositoryProvider = Provider<InvoiceRepository>(
  (ref) => SqfliteInvoiceRepository(),
);

final paymentRepositoryProvider = Provider<PaymentRepository>(
  (ref) => SqflitePaymentRepository(),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SqfliteSettingsRepository(),
);

final addPurchaseUseCaseProvider = Provider<AddPurchaseUseCase>((ref) {
  return AddPurchaseUseCase(
    dbFuture: ref.watch(databaseProvider.future),
    customers: ref.watch(customerRepositoryProvider),
    invoices: ref.watch(invoiceRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
    products: ref.watch(productRepositoryProvider),
    settings: ref.watch(settingsRepositoryProvider),
  );
});

final recordPaymentUseCaseProvider = Provider<RecordPaymentUseCase>((ref) {
  return RecordPaymentUseCase(
    dbFuture: ref.watch(databaseProvider.future),
    customers: ref.watch(customerRepositoryProvider),
    payments: ref.watch(paymentRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
  );
});

final voidInvoiceUseCaseProvider = Provider<VoidInvoiceUseCase>((ref) {
  return VoidInvoiceUseCase(
    dbFuture: ref.watch(databaseProvider.future),
    invoices: ref.watch(invoiceRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
  );
});

final voidPaymentUseCaseProvider = Provider<VoidPaymentUseCase>((ref) {
  return VoidPaymentUseCase(
    dbFuture: ref.watch(databaseProvider.future),
    payments: ref.watch(paymentRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
  );
});

final recordCorrectionUseCaseProvider =
    Provider<RecordCorrectionUseCase>((ref) {
  return RecordCorrectionUseCase(
    dbFuture: ref.watch(databaseProvider.future),
    customers: ref.watch(customerRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
  );
});
