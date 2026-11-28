import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../l10n/strings_ar.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

/// لوحة التحكم (المسار `/`).
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(dashboardProvider);

    return dashboard.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => ErrorView(
        message: StringsAr.errorLoading,
        onRetry: () => ref.invalidate(dashboardProvider),
      ),
      data: (data) {
        final theme = Theme.of(context);
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(dashboardProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: StringsAr.searchDashboardHint,
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (query) {
                  ref.read(customersSearchQueryProvider.notifier).state =
                      query;
                  context.go('/customers');
                },
              ),
              const SizedBox(height: 16),
              _SummaryCard(
                label: StringsAr.totalOutstanding,
                value: Money.formatPiasters(data.totalOutstandingPiasters),
                icon: Icons.account_balance_wallet,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _SummaryCard(
                      label: StringsAr.debtorsCount,
                      value: '${data.debtorCount}',
                      icon: Icons.people,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryCard(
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
              const SizedBox(height: 16),
              BigButton(
                label: StringsAr.addCustomer,
                icon: Icons.person_add,
                onPressed: () => context.go('/customers'),
              ),
              const SizedBox(height: 24),
              Text(
                StringsAr.recentTransactions,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (data.recentEntries.isEmpty)
                const EmptyState(
                  icon: Icons.receipt_long,
                  message: StringsAr.noTransactionsYet,
                )
              else
                ...data.recentEntries.map(
                  (entry) => Card(
                    child: ListTile(
                      leading: Icon(
                        entry.entry.amountPiasters > 0
                            ? Icons.arrow_upward
                            : Icons.arrow_downward,
                        color: entry.entry.amountPiasters > 0
                            ? theme.colorScheme.error
                            : Colors.green.shade700,
                      ),
                      title: Text(entry.customerName),
                      subtitle: Text(
                        formatDaynDate(entry.entry.occurredAt),
                      ),
                      trailing: Text(
                        '${entry.entry.amountPiasters > 0 ? '+' : '−'}'
                        '${Money.formatPiasters(entry.entry.amountPiasters.abs())}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: entry.entry.amountPiasters > 0
                              ? theme.colorScheme.error
                              : Colors.green.shade700,
                        ),
                      ),
                      onTap: () =>
                          context.push('/customers/${entry.entry.customerId}'),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              Text(
                StringsAr.topDebtors,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (data.topDebtors.isEmpty)
                const EmptyState(
                  icon: Icons.people,
                  message: StringsAr.noDebtors,
                )
              else
                ...data.topDebtors.map(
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
                        '/customers/${debtor.customer.id}',
                      ),
                    ),
                  ),
                ),
              if (data.topDebtors.isEmpty &&
                  data.recentEntries.isEmpty) ...[
                const SizedBox(height: 16),
                const EmptyState(
                  icon: Icons.store,
                  message: StringsAr.noCustomersYet,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const _SummaryCard({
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
