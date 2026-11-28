import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../../core/quantity.dart';
import '../entities/invoice.dart';
import '../entities/ledger_entry.dart';
import '../repositories/repositories.dart';
import 'base.dart';

/// مدخل إضافة فاتورة شراء من الواجهة.
class AddPurchaseInput {
  final String customerId;
  final List<InvoiceItemInput> items;
  final DateTime occurredAt;
  final String? note;

  /// مفتاح عدم تكرار — يُولَّد تلقائيًا إذا لم يُمرَّر (F-07).
  final String? idempotencyKey;

  const AddPurchaseInput({
    required this.customerId,
    required this.items,
    required this.occurredAt,
    this.note,
    this.idempotencyKey,
  });
}

/// حالة استخدام: إضافة فاتورة شراء (FR-04).
///
/// القواعد المطبَّقة:
/// - F-01: الفاتورة + أصنافها + قيد الدفتر في معاملة واحدة.
/// - F-03: الإجمالي = مجموع إجماليات السطور.
/// - F-07: إعادة إرسال نفس مفتاح عدم التكرار تُرجع الفاتورة الموجودة.
/// - F-08: رقم فاتورة متسلسل.
/// - F-09: الكميات > 0 والأسعار ≥ 0.
/// - الزبون المؤرشف لا يقبل فواتير جديدة (FR-02).
class AddPurchaseUseCase extends DatabaseUseCase {
  final CustomerRepository customers;
  final InvoiceRepository invoices;
  final LedgerRepository ledger;
  final ProductRepository products;
  final SettingsRepository settings;

  static const _uuid = Uuid();

  AddPurchaseUseCase({
    required super.dbFuture,
    required this.customers,
    required this.invoices,
    required this.ledger,
    required this.products,
    required this.settings,
  });

  Future<Invoice> call(AddPurchaseInput input) async {
    if (input.items.isEmpty) {
      throw const InvalidInputException('الفاتورة تحتاج صنفًا واحدًا على الأقل');
    }
    final idempotencyKey = input.idempotencyKey ?? _uuid.v4();

    return inTransaction((txn) async {
      final customer = await customers.getById(txn, input.customerId);
      if (customer == null) {
        throw const NotFoundException('الزبون غير موجود');
      }
      if (customer.isArchived) {
        throw const CustomerArchivedException(
          'الزبون مؤرشف ولا يقبل فواتير جديدة',
        );
      }

      // التحقق من الأصناف وحساب الإجماليات (قبل أي كتابة).
      var total = 0;
      final preparedItems = <({InvoiceItemInput input, int quantityMilli, int lineTotal})>[];
      for (final item in input.items) {
        if (item.productName.trim().isEmpty) {
          throw const InvalidInputException('اسم المنتج مطلوب');
        }
        // حدود أطوال النصوص (المرحلة 9): نص بلا حد كان يقبل ميجابايتات.
        if (item.productName.trim().length > 100) {
          throw const InvalidInputException('اسم المنتج طويل جدًا');
        }
        if (item.unit.trim().isEmpty) {
          throw const InvalidInputException('الوحدة مطلوبة');
        }
        if (item.unit.trim().length > 30) {
          throw const InvalidInputException('الوحدة طويلة جدًا');
        }
        late final int quantityMilli;
        try {
          quantityMilli = Quantity.fromDecimalString(item.quantityText).milli;
        } on FormatException {
          throw const InvalidInputException('الكمية يجب أن تكون أكبر من صفر');
        }
        if (item.unitPricePiasters < 0) {
          throw const InvalidInputException('السعر لا يمكن أن يكون سالبًا');
        }
        late final int lineTotal;
        try {
          lineTotal =
              Quantity.lineTotalFor(quantityMilli, item.unitPricePiasters);
        } on ArgumentError {
          // فيض في ضرب الكمية × السعر (المرحلة 9).
          throw const InvalidInputException('المبلغ أكبر من الحد المسموح');
        }
        // فيض الإجمالي التراكمي مع أصناف كثيرة.
        if (lineTotal > Quantity.maxInt64 - total) {
          throw const InvalidInputException('المبلغ أكبر من الحد المسموح');
        }
        total += lineTotal;
        preparedItems.add((
          input: item,
          quantityMilli: quantityMilli,
          lineTotal: lineTotal,
        ));
      }

      // عدم التكرار: إعادة نفس المفتاح تُرجع الفاتورة الموجودة (F-07).
      final existing =
          await invoices.getByIdempotencyKey(txn, idempotencyKey);
      if (existing != null) {
        return existing;
      }

      final now = DateTime.now();
      final invoiceId = _uuid.v4();
      final invoiceNumber = await settings.nextInvoiceNumber(txn);

      // ذاكرة المنتجات: تحديث السعر الأخير والوحدة لكل صنف (FR-06).
      final items = <InvoiceItem>[];
      for (var i = 0; i < preparedItems.length; i++) {
        final prepared = preparedItems[i];
        final product = await products.upsertByName(
          txn,
          name: prepared.input.productName,
          unit: prepared.input.unit,
          lastUnitPricePiasters: prepared.input.unitPricePiasters,
        );
        items.add(
          InvoiceItem(
            id: _uuid.v4(),
            invoiceId: invoiceId,
            productId: product.id,
            productName: prepared.input.productName.trim(),
            unit: prepared.input.unit.trim(),
            quantityMilli: prepared.quantityMilli,
            unitPricePiasters: prepared.input.unitPricePiasters,
            lineTotalPiasters: prepared.lineTotal,
            sortOrder: i,
          ),
        );
      }

      final invoice = Invoice(
        id: invoiceId,
        customerId: input.customerId,
        invoiceNumber: invoiceNumber,
        totalAmountPiasters: total,
        occurredAt: input.occurredAt,
        createdAt: now,
        note: input.note?.trim().isEmpty == true ? null : input.note?.trim(),
        idempotencyKey: idempotencyKey,
        items: items,
      );
      await invoices.insert(txn, invoice);
      await invoices.insertItems(txn, invoiceId, items);

      // قيد الدفتر: زيادة الدين بالمبلغ الكلي (F-01).
      await ledger.insert(
        txn,
        LedgerEntry(
          id: _uuid.v4(),
          customerId: input.customerId,
          entryType: 'purchase',
          amountPiasters: total,
          sourceType: 'invoice',
          sourceId: invoiceId,
          occurredAt: input.occurredAt,
          createdAt: now,
          note: input.note?.trim().isEmpty == true ? null : input.note?.trim(),
        ),
      );

      return invoice;
    });
  }
}
