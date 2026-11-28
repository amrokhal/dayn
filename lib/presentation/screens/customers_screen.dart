import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../l10n/strings_ar.dart';
import '../providers/providers.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';
import '../widgets/customer_form_dialog.dart';

enum _SortMode { byName, byBalance }

/// قائمة الزبائن (المسار `/customers`).
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  late final TextEditingController _searchController;
  _SortMode _sortMode = _SortMode.byName;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(customersSearchQueryProvider),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddCustomerDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => CustomerFormDialog(
        title: StringsAr.newCustomer,
        onSave: (name, phone, notes) async {
          final db = await ref.read(databaseProvider.future);
          final customersRepo = ref.read(customerRepositoryProvider);
          await db.transaction(
            (txn) => customersRepo.create(
              txn,
              name: name,
              phone: phone,
              notes: notes,
            ),
          );
          bumpRefreshTick(ref);
        },
      ),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(StringsAr.customerAdded)),
      );
    }
  }

  Future<void> _archiveCustomer(String id, bool archive) async {
    final db = await ref.read(databaseProvider.future);
    final repo = ref.read(customerRepositoryProvider);
    await db.transaction(
      (txn) => archive
          ? repo.archive(txn, id)
          : repo.unarchive(txn, id),
    );
    bumpRefreshTick(ref);
  }

  @override
  Widget build(BuildContext context) {
    final searchQuery = ref.watch(customersSearchQueryProvider);
    final customersAsync = ref.watch(customersProvider(searchQuery));
    final archivedAsync = ref.watch(archivedCustomersProvider);

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: StringsAr.searchCustomersHint,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (value) {
                    ref.read(customersSearchQueryProvider.notifier).state =
                        value;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(StringsAr.sort, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButton<_SortMode>(
                        value: _sortMode,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                            value: _SortMode.byName,
                            child: Text(StringsAr.sortByName),
                          ),
                          DropdownMenuItem(
                            value: _SortMode.byBalance,
                            child: Text(StringsAr.sortByBalance),
                          ),
                        ],
                        onChanged: (mode) {
                          if (mode != null) {
                            setState(() => _sortMode = mode);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: customersAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (error, _) => ErrorView(
                message: StringsAr.errorLoading,
                onRetry: () => ref.invalidate(customersProvider(searchQuery)),
              ),
              data: (customers) {
                var shown = List.of(customers);
                if (_sortMode == _SortMode.byBalance) {
                  shown.sort(
                    (a, b) =>
                        b.balancePiasters.compareTo(a.balancePiasters),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    if (shown.isEmpty)
                      EmptyState(
                        icon: Icons.people,
                        message: searchQuery.isEmpty
                            ? StringsAr.noCustomersYet
                            : StringsAr.noCustomersFound,
                      )
                    else
                      ...shown.map(
                        (entry) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.person),
                            title: Text(entry.customer.name),
                            subtitle: entry.customer.phone == null
                                ? null
                                : Text(entry.customer.phone!),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  Money.formatPiasters(
                                    entry.balancePiasters,
                                  ),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: entry.balancePiasters > 0
                                        ? Theme.of(context).colorScheme.error
                                        : null,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.archive_outlined),
                                  tooltip: StringsAr.archive,
                                  onPressed: () => _archiveCustomer(
                                    entry.customer.id,
                                    true,
                                  ),
                                ),
                              ],
                            ),
                            onTap: () => context.push(
                              '/customers/${entry.customer.id}',
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    archivedAsync.when(
                      loading: () => const SizedBox.shrink(),
                      error: (error, _) => const SizedBox.shrink(),
                      data: (archived) {
                        if (archived.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return ExpansionTile(
                          title: Text(
                            '${StringsAr.archivedCustomers} (${archived.length})',
                          ),
                          children: archived.map(
                            (entry) => Card(
                              child: ListTile(
                                leading: const Icon(Icons.person_off),
                                title: Text(entry.customer.name),
                                subtitle: Text(StringsAr.archived),
                                trailing: TextButton(
                                  onPressed: () => _archiveCustomer(
                                    entry.customer.id,
                                    false,
                                  ),
                                  child: Text(StringsAr.unarchive),
                                ),
                                onTap: () => context.push(
                                  '/customers/${entry.customer.id}',
                                ),
                              ),
                            ),
                          ).toList(),
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddCustomerDialog,
        icon: const Icon(Icons.person_add),
        label: Text(StringsAr.addCustomer),
      ),
    );
  }
}
