import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/money.dart';
import '../../l10n/strings_ar.dart';
import '../../services/pdf_service.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

/// كشف حساب زبون (المسار `/reports/customer/:id`).
///
/// زر «تصدير PDF» يولّد كشف حساب عربي RTL بخط Tajawal ويشاركه عبر
/// ورقة مشاركة النظام (المرحلة 7).
class CustomerStatementScreen extends ConsumerStatefulWidget {
  final String customerId;

  const CustomerStatementScreen({super.key, required this.customerId});

  @override
  ConsumerState<CustomerStatementScreen> createState() =>
      _CustomerStatementScreenState();
}

class _CustomerStatementScreenState
    extends ConsumerState<CustomerStatementScreen> {
  bool _exporting = false;

  String _entryLabel(String entryType) {
    switch (entryType) {
      case 'purchase':
        return StringsAr.invoice;
      case 'payment':
        return StringsAr.payment;
      case 'correction':
        return StringsAr.correction;
      case 'reversal':
        return StringsAr.reversal;
      default:
        return entryType;
    }
  }

  /// توليد PDF كشف الحساب ومشاركته. يعرض رسالة خطأ عند الفشل.
  Future<void> _exportPdf(CustomerDetailData data) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final fonts = await PdfFonts.load();
      var totalPurchases = 0;
      var totalPayments = 0;
      for (final entry in data.ledgerEntries) {
        if (entry.isVoid) continue;
        if (entry.entryType == 'purchase') {
          totalPurchases += entry.amountPiasters;
        } else if (entry.entryType == 'payment') {
          totalPayments += -entry.amountPiasters;
        }
      }
      final bytes = await PdfService.customerStatement(
        fonts: fonts,
        customerName: data.customer.name,
        customerPhone: data.customer.phone,
        balancePiasters: data.balancePiasters,
        totalPurchasesPiasters: totalPurchases,
        totalPaymentsPiasters: totalPayments,
        entries: data.ledgerEntries,
        generatedAt: DateTime.now(),
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'dayn-statement-${data.customer.name}.pdf',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(StringsAr.pdfError)),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(customerDetailProvider(widget.customerId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(StringsAr.customerStatement)),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: StringsAr.errorLoading,
          onRetry: () =>
              ref.invalidate(customerDetailProvider(widget.customerId)),
        ),
        data: (data) {
          // الرصيد الجاري لكل صف: نبدأ من الرصيد الحالي ونتحرك
          // من الأحدث للأقدم، ونطرح مبلغ كل قيد بعد عرضه.
          var running = data.balancePiasters;
          final rows = <({int runningAfter, String label, int amount, DateTime date, String? note})>[];
          final entries = List.of(data.ledgerEntries)
            ..sort((a, b) {
              final byDate = b.occurredAt.compareTo(a.occurredAt);
              return byDate != 0
                  ? byDate
                  : b.createdAt.compareTo(a.createdAt);
            });
          var totalPurchases = 0;
          var totalPayments = 0;
          for (final entry in data.ledgerEntries) {
            if (entry.entryType == 'purchase') {
              totalPurchases += entry.amountPiasters;
            } else if (entry.entryType == 'payment') {
              totalPayments += -entry.amountPiasters;
            }
          }
          for (final entry in entries) {
            rows.add((
              runningAfter: running,
              label: _entryLabel(entry.entryType),
              amount: entry.amountPiasters,
              date: entry.occurredAt,
              note: entry.note,
            ));
            running -= entry.amountPiasters;
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.customer.name,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${StringsAr.currentBalance}: '
                        '${Money.formatPiasters(data.balancePiasters)}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: data.balancePiasters > 0
                              ? theme.colorScheme.error
                              : Colors.green.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${StringsAr.totalPurchases}: '
                        '${Money.formatPiasters(totalPurchases)}',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        '${StringsAr.totalPayments}: '
                        '${Money.formatPiasters(totalPayments)}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              BigButton(
                label: _exporting
                    ? StringsAr.pdfGenerating
                    : StringsAr.exportPdf,
                icon: Icons.picture_as_pdf,
                onPressed: _exporting ? null : () => _exportPdf(data),
              ),
              const SizedBox(height: 16),
              if (rows.isEmpty)
                const EmptyState(
                  icon: Icons.receipt_long,
                  message: StringsAr.noHistoryYet,
                )
              else
                ...rows.map(
                  (row) => Card(
                    child: ListTile(
                      leading: Icon(
                        row.amount > 0
                            ? Icons.arrow_upward
                            : Icons.arrow_downward,
                        color: row.amount > 0
                            ? theme.colorScheme.error
                            : Colors.green.shade700,
                      ),
                      title: Text(row.label),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatDaynDate(row.date)),
                          if (row.note != null) Text(row.note!),
                          Text(
                            '${StringsAr.runningBalance}: '
                            '${Money.formatPiasters(row.runningAfter)}',
                          ),
                        ],
                      ),
                      trailing: Text(
                        '${row.amount > 0 ? '+' : '−'}'
                        '${Money.formatPiasters(row.amount.abs())}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: row.amount > 0
                              ? theme.colorScheme.error
                              : Colors.green.shade700,
                        ),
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
