import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../core/money.dart';
import '../../l10n/strings_ar.dart';
import '../../services/pdf_service.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

/// التقارير (المسار `/reports`).
///
/// زر «تصدير ملخص PDF» يولّد ملخصًا عربيًا RTL بخط Tajawal ويشاركه عبر
/// ورقة مشاركة النظام (المرحلة 7).
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _exporting = false;

  /// توليد ملخص التقرير PDF ومشاركته.
  Future<void> _exportSummaryPdf(ReportsData data) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final fonts = await PdfFonts.load();
      final bytes = await PdfService.summaryReport(
        fonts: fonts,
        data: SummaryReportData(
          totalOutstandingPiasters: data.totalOutstandingPiasters,
          totalPaymentsPiasters: data.totalPaymentsPiasters,
          debtorCount: data.debtorCount,
          debtors: data.debtors
              .map(
                (d) => DebtorSummary(
                  name: d.customer.name,
                  balancePiasters: d.balancePiasters,
                ),
              )
              .toList(),
          monthPurchasesPiasters: data.monthPurchasesPiasters,
          monthPaymentsPiasters: data.monthPaymentsPiasters,
          todayPurchasesPiasters: data.todayPurchasesPiasters,
          todayPaymentsPiasters: data.todayPaymentsPiasters,
        ),
        generatedAt: DateTime.now(),
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'dayn-summary-report.pdf',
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
    final reports = ref.watch(reportsProvider);
    final theme = Theme.of(context);

    return reports.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => ErrorView(
        message: StringsAr.errorLoading,
        onRetry: () => ref.invalidate(reportsProvider),
      ),
      data: (data) {
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(reportsProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              BigButton(
                label: _exporting
                    ? StringsAr.pdfGenerating
                    : StringsAr.exportSummaryPdf,
                icon: Icons.picture_as_pdf,
                onPressed:
                    _exporting ? null : () => _exportSummaryPdf(data),
              ),
              const SizedBox(height: 16),
              _TotalCard(
                label: StringsAr.totalOutstanding,
                value: Money.formatPiasters(data.totalOutstandingPiasters),
                icon: Icons.account_balance_wallet,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TotalCard(
                      label: StringsAr.debtorsCount,
                      value: '${data.debtorCount}',
                      icon: Icons.people,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TotalCard(
                      label: StringsAr.totalPaymentsReceived,
                      value: Money.formatPiasters(
                        data.totalPaymentsPiasters,
                      ),
                      icon: Icons.payments,
                      color: Colors.green.shade700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                StringsAr.thisMonth,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.shopping_cart),
                      title: Text(StringsAr.monthPurchases),
                      trailing: Text(
                        Money.formatPiasters(data.monthPurchasesPiasters),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.payments),
                      title: Text(StringsAr.monthPayments),
                      trailing: Text(
                        Money.formatPiasters(data.monthPaymentsPiasters),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(StringsAr.today, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.shopping_cart),
                      title: Text(StringsAr.todayPurchases),
                      trailing: Text(
                        Money.formatPiasters(data.todayPurchasesPiasters),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.payments),
                      title: Text(StringsAr.todayPayments),
                      trailing: Text(
                        Money.formatPiasters(data.todayPaymentsPiasters),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(StringsAr.debtors, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              if (data.debtors.isEmpty)
                const EmptyState(
                  icon: Icons.people,
                  message: StringsAr.noDebtors,
                )
              else
                ...data.debtors.map(
                  (debtor) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.person),
                      title: Text(debtor.customer.name),
                      trailing: Text(
                        Money.formatPiasters(debtor.balancePiasters),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.error,
                        ),
                      ),
                      onTap: () => context.push(
                        '/reports/customer/${debtor.customer.id}',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TotalCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const _TotalCard({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color ?? theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(label, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
