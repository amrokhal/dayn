import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../core/money.dart';
import '../../core/quantity.dart';
import '../../domain/entities/customer.dart';
import '../../domain/entities/invoice.dart';
import '../../l10n/strings_ar.dart';
import '../providers/providers.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';
import '../widgets/customer_form_dialog.dart';

/// عنصر واحد في سجل الزبون (فاتورة أو دفعة).
class _HistoryItem {
  final String kind; // 'invoice' أو 'payment'
  final String id;
  final String title;
  final int amountPiasters; // موجب للشراء، سالب للدفعة
  final DateTime occurredAt;
  final bool isVoid;
  final String? voidReason;
  final List<InvoiceItem> items;
  final String? note;

  const _HistoryItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.amountPiasters,
    required this.occurredAt,
    required this.isVoid,
    this.voidReason,
    this.items = const [],
    this.note,
  });
}

/// تفاصيل الزبون (المسار `/customers/:id`).
class CustomerDetailScreen extends ConsumerWidget {
  final String customerId;

  const CustomerDetailScreen({super.key, required this.customerId});

  List<_HistoryItem> _buildHistory(CustomerDetailData data) {
    final items = <_HistoryItem>[];
    for (final invoice in data.invoices) {
      items.add(
        _HistoryItem(
          kind: 'invoice',
          id: invoice.id,
          title: '${StringsAr.invoice} ${invoice.invoiceNumber}',
          amountPiasters: invoice.totalAmountPiasters,
          occurredAt: invoice.occurredAt,
          isVoid: invoice.isVoid,
          voidReason: invoice.voidReason,
          items: invoice.items,
          note: invoice.note,
        ),
      );
    }
    for (final payment in data.payments) {
      items.add(
        _HistoryItem(
          kind: 'payment',
          id: payment.id,
          title: StringsAr.payment,
          amountPiasters: -payment.amountPiasters,
          occurredAt: payment.occurredAt,
          isVoid: payment.isVoid,
          voidReason: payment.voidReason,
          note: payment.note,
        ),
      );
    }
    items.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return items;
  }

  /// حوار تعديل بيانات الزبون (الاسم إجباري، الهاتف والملاحظات اختياريان).
  ///
  /// يُبنى [Customer] جديد بالقيم المعدَّلة صراحةً (لا `copyWith`) حتى
  /// يمكن مسح الهاتف أو الملاحظات إلى `null` عند تفريغ الحقل.
  Future<void> _showEditCustomerDialog(
    BuildContext context,
    WidgetRef ref,
    CustomerDetailData data,
  ) async {
    final customer = data.customer;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => CustomerFormDialog(
        title: StringsAr.editCustomer,
        initialName: customer.name,
        initialPhone: customer.phone,
        initialNotes: customer.notes,
        onSave: (name, phone, notes) async {
          final updated = Customer(
            id: customer.id,
            name: name,
            phone: phone,
            notes: notes,
            isArchived: customer.isArchived,
            createdAt: customer.createdAt,
            updatedAt: customer.updatedAt,
          );
          final db = await ref.read(databaseProvider.future);
          final repo = ref.read(customerRepositoryProvider);
          await db.transaction((txn) => repo.update(txn, updated));
          bumpRefreshTick(ref);
        },
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(StringsAr.customerUpdated)),
      );
    }
  }

  Future<void> _confirmVoid(
    BuildContext context,
    WidgetRef ref,
    _HistoryItem item,
  ) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _VoidReasonDialog(
        title: item.kind == 'invoice'
            ? StringsAr.voidInvoiceTitle
            : StringsAr.voidPaymentTitle,
      ),
    );
    if (reason == null || !context.mounted) return;
    try {
      if (item.kind == 'invoice') {
        await ref
            .read(voidInvoiceUseCaseProvider)
            .call(item.id, reason: reason);
      } else {
        await ref
            .read(voidPaymentUseCaseProvider)
            .call(item.id, reason: reason);
      }
      bumpRefreshTick(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(StringsAr.voidDone)),
        );
      }
    } on DaynException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(customerDetailProvider(customerId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(StringsAr.customerDetails)),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: StringsAr.errorLoading,
          onRetry: () =>
              ref.invalidate(customerDetailProvider(customerId)),
        ),
        data: (data) {
          final customer = data.customer;
          final archived = customer.isArchived;
          final history = _buildHistory(data);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.person, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              customer.name,
                              style: theme.textTheme.headlineSmall,
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('edit-customer-button'),
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: StringsAr.edit,
                            onPressed: () => _showEditCustomerDialog(
                              context,
                              ref,
                              data,
                            ),
                          ),
                          if (archived)
                            Chip(
                              label: Text(StringsAr.archived),
                              avatar: const Icon(Icons.archive, size: 18),
                            ),
                        ],
                      ),
                      if (customer.phone != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          customer.phone!,
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                      if (customer.notes != null) ...[
                        const SizedBox(height: 8),
                        Text(customer.notes!),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        StringsAr.currentBalance,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        Money.formatPiasters(data.balancePiasters),
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: data.balancePiasters > 0
                              ? theme.colorScheme.error
                              : Colors.green.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (archived) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          StringsAr.errorCustomerArchived,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: BigButton(
                      label: StringsAr.addPurchase,
                      icon: Icons.add_shopping_cart,
                      onPressed: archived
                          ? null
                          : () => context.push(
                                '/customers/$customerId/invoice/new',
                              ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: BigButton(
                      label: StringsAr.recordPaymentButton,
                      icon: Icons.payments,
                      onPressed: archived
                          ? null
                          : () => context.push(
                                '/customers/$customerId/payment/new',
                              ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () =>
                    context.push('/reports/customer/$customerId'),
                icon: const Icon(Icons.receipt_long),
                label: Text(StringsAr.customerStatement),
              ),
              const SizedBox(height: 8),
              Text(StringsAr.history, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              if (history.isEmpty)
                const EmptyState(
                  icon: Icons.history,
                  message: StringsAr.noHistoryYet,
                )
              else
                ...history.map(
                  (item) => Card(
                    child: ListTile(
                      leading: Icon(
                        item.kind == 'invoice'
                            ? Icons.shopping_cart
                            : Icons.payments,
                        color: item.amountPiasters > 0
                            ? theme.colorScheme.error
                            : Colors.green.shade700,
                      ),
                      title: Text(
                        item.isVoid
                            ? '${item.title} (${StringsAr.voided})'
                            : item.title,
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatDaynDate(item.occurredAt)),
                          for (final line in item.items)
                            Text(
                              '${line.productName} — '
                              '${Quantity(line.quantityMilli).formatWithUnit(line.unit)}'
                              ' × ${Money.formatPiasters(line.unitPricePiasters)}'
                              ' = ${Money.formatPiasters(line.lineTotalPiasters)}',
                            ),
                          if (item.note != null) Text(item.note!),
                          if (item.isVoid && item.voidReason != null)
                            Text(
                              '${StringsAr.voidReason}: ${item.voidReason}',
                            ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${item.amountPiasters > 0 ? '+' : '−'}'
                            '${Money.formatPiasters(item.amountPiasters.abs())}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: item.amountPiasters > 0
                                  ? theme.colorScheme.error
                                  : Colors.green.shade700,
                            ),
                          ),
                          if (!item.isVoid)
                            IconButton(
                              icon: const Icon(Icons.undo),
                              tooltip: StringsAr.voidAction,
                              onPressed: () =>
                                  _confirmVoid(context, ref, item),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// حوار طلب سبب الإلغاء.
///
/// متحكم النص مملوك لـ [State] ويُتخلَّص منه في [State.dispose] فقط،
/// لنفس سبب [CustomerFormDialog]: التخلص منه بعد عودة `showDialog`
/// يلمسه أثناء حركة خروج الحوار فيرمي «used after being disposed».
class _VoidReasonDialog extends StatefulWidget {
  final String title;

  const _VoidReasonDialog({required this.title});

  @override
  State<_VoidReasonDialog> createState() => _VoidReasonDialogState();
}

class _VoidReasonDialogState extends State<_VoidReasonDialog> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(StringsAr.voidConfirm),
          const SizedBox(height: 16),
          TextField(
            controller: _reasonController,
            decoration: const InputDecoration(
              labelText: StringsAr.voidReason,
              hintText: StringsAr.voidReasonHint,
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(StringsAr.cancel),
        ),
        ElevatedButton(
          onPressed: () {
            final value = _reasonController.text.trim();
            if (value.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text(StringsAr.voidReasonHint)),
              );
              return;
            }
            Navigator.of(context).pop(value);
          },
          child: Text(StringsAr.voidAction),
        ),
      ],
    );
  }
}
