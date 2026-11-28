import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../l10n/strings_ar.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

/// المنتجات — ذاكرة اقتراحات فقط (المسار `/products`).
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchController = TextEditingController();
  var _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);

    return productsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => ErrorView(
        message: StringsAr.errorLoading,
        onRetry: () => ref.invalidate(productsProvider),
      ),
      data: (products) {
        final query = _query.trim();
        final shown = query.isEmpty
            ? products
            : products
                .where((p) => p.name.contains(query))
                .toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        StringsAr.productsNote,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: StringsAr.searchProductsHint,
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 16),
            if (shown.isEmpty)
              const EmptyState(
                icon: Icons.inventory_2,
                message: StringsAr.noProductsYet,
              )
            else
              ...shown.map(
                (product) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.inventory_2),
                    title: Text(product.name),
                    subtitle: Text(
                      '${StringsAr.defaultUnit}: ${product.defaultUnit}',
                    ),
                    trailing: Text(
                      product.lastUnitPricePiasters == null
                          ? StringsAr.noPrice
                          : Money.formatPiasters(
                              product.lastUnitPricePiasters!,
                            ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
