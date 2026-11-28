import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/money.dart';
import '../../core/quantity.dart';
import '../../domain/entities/invoice.dart';
import '../../domain/entities/product.dart';
import '../../domain/usecases/add_purchase_usecase.dart';
import '../../l10n/strings_ar.dart';
import '../providers/providers.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

class _ItemState {
  TextEditingController nameController = TextEditingController();

  /// true عندما يكون [nameController] هو المتحكم الداخلي لـ Autocomplete
  /// (هو من يتولى التخلص منه، فلا نتخلص منه نحن).
  bool nameControllerIsExternal = false;
  final TextEditingController unitController = TextEditingController();
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController priceController = TextEditingController();

  void dispose() {
    if (!nameControllerIsExternal) {
      nameController.dispose();
    }
    unitController.dispose();
    quantityController.dispose();
    priceController.dispose();
  }
}

/// فاتورة شراء جديدة (المسار `/customers/:id/invoice/new`).
class NewInvoiceScreen extends ConsumerStatefulWidget {
  final String customerId;

  const NewInvoiceScreen({super.key, required this.customerId});

  @override
  ConsumerState<NewInvoiceScreen> createState() => _NewInvoiceScreenState();
}

class _NewInvoiceScreenState extends ConsumerState<NewInvoiceScreen> {
  final List<_ItemState> _items = [_ItemState()];
  final _noteController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  var _saving = false;

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  int? _lineTotal(_ItemState item) {
    try {
      final quantityMilli =
          Quantity.fromDecimalString(item.quantityController.text).milli;
      final price = parsePoundsToPiasters(item.priceController.text);
      if (price == null) return null;
      return Quantity.lineTotalFor(quantityMilli, price);
    } on FormatException {
      return null;
    }
  }

  int get _invoiceTotal {
    var total = 0;
    for (final item in _items) {
      total += _lineTotal(item) ?? 0;
    }
    return total;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _save() async {
    if (_saving || _items.isEmpty) return;
    final inputs = <InvoiceItemInput>[];
    for (final item in _items) {
      final name = item.nameController.text.trim();
      final unit = item.unitController.text.trim();
      final price = parsePoundsToPiasters(item.priceController.text);
      int? quantityMilli;
      try {
        quantityMilli =
            Quantity.fromDecimalString(item.quantityController.text).milli;
      } on FormatException {
        quantityMilli = null;
      }
      if (name.isEmpty ||
          unit.isEmpty ||
          price == null ||
          quantityMilli == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(StringsAr.errorInvalidItem)),
        );
        return;
      }
      inputs.add(
        InvoiceItemInput(
          productName: name,
          unit: unit,
          quantityText: item.quantityController.text.trim(),
          unitPricePiasters: price,
        ),
      );
    }
    setState(() => _saving = true);
    try {
      await ref.read(addPurchaseUseCaseProvider).call(
            AddPurchaseInput(
              customerId: widget.customerId,
              items: inputs,
              occurredAt: _selectedDate,
              note: _noteController.text.trim().isEmpty
                  ? null
                  : _noteController.text.trim(),
            ),
          );
      bumpRefreshTick(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(StringsAr.invoiceSaved)),
      );
      Navigator.of(context).pop();
    } on DaynException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(customerDetailProvider(widget.customerId));
    final productsAsync = ref.watch(productsProvider);
    final products = productsAsync.valueOrNull ?? const <Product>[];

    return Scaffold(
      appBar: AppBar(title: Text(StringsAr.newInvoice)),
      body: ListView(
        key: const ValueKey('invoice-form-list'),
        padding: const EdgeInsets.all(16),
        children: [
          detail.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Text(StringsAr.errorCustomerNotFound),
            data: (data) => Card(
              child: ListTile(
                leading: const Icon(Icons.person),
                title: Text(
                  data.customer.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: Text(
                  '${StringsAr.currentBalance}: '
                  '${Money.formatPiasters(data.balancePiasters)}',
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ..._items.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;
            final lineTotal = _lineTotal(item);
            return Card(
              key: ValueKey('invoice-item-$index'),
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${StringsAr.invoice} ${index + 1}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Spacer(),
                        if (_items.length > 1)
                          IconButton(
                            key: ValueKey('remove-item-$index'),
                            icon: const Icon(Icons.delete_outline),
                            tooltip: StringsAr.removeItem,
                            onPressed: () {
                              final removed = _items.removeAt(index);
                              setState(() {});
                              // التخلص من المتحكمات بعد إزالة الصنف من
                              // الشجرة؛ التخلص قبل ذلك يجعل حالات
                              // TextField تلمس متحكمًا متخلَّصًا منه عند
                              // فك ارتباطها أثناء إعادة البناء.
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => removed.dispose(),
                              );
                            },
                          ),
                      ],
                    ),
                    Autocomplete<String>(
                      optionsBuilder: (textEditingValue) {
                        final query = textEditingValue.text.trim();
                        if (query.isEmpty) {
                          return const Iterable<String>.empty();
                        }
                        return products
                            .where(
                              (p) => p.name.startsWith(query),
                            )
                            .map((p) => p.name);
                      },
                      onSelected: (name) {
                        Product? product;
                        for (final p in products) {
                          if (p.name == name) {
                            product = p;
                            break;
                          }
                        }
                        if (product != null) {
                          // نسخة غير قابلة للـ null لأن الترقية لا تعبر إغلاق setState.
                          final selectedProduct = product;
                          setState(() {
                            if (item.unitController.text.isEmpty) {
                              item.unitController.text =
                                  selectedProduct.defaultUnit;
                            }
                            if (item.priceController.text.isEmpty &&
                                selectedProduct.lastUnitPricePiasters !=
                                    null) {
                              final pounds =
                                  selectedProduct.lastUnitPricePiasters! / 100;
                              item.priceController.text =
                                  pounds % 1 == 0
                                      ? pounds.toInt().toString()
                                      : pounds.toString();
                            }
                          });
                        }
                      },
                      fieldViewBuilder:
                          (context, controller, focusNode, onSubmitted) {
                        if (!identical(item.nameController, controller)) {
                          // التخلص من المتحكم الذي أنشأناه نحن؛
                          // المتحكم الجديد ملك Autocomplete ويتخلص منه هو.
                          if (!item.nameControllerIsExternal) {
                            item.nameController.dispose();
                          }
                          item.nameController = controller;
                          item.nameControllerIsExternal = true;
                        }
                        return TextField(
                          key: ValueKey('item-$index-name'),
                          controller: controller,
                          focusNode: focusNode,
                          decoration: const InputDecoration(
                            labelText: StringsAr.productName,
                            hintText: StringsAr.productNameHint,
                            border: OutlineInputBorder(),
                          ),
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => setState(() {}),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: ValueKey('item-$index-unit'),
                      controller: item.unitController,
                      decoration: const InputDecoration(
                        labelText: StringsAr.unit,
                        hintText: StringsAr.unitHint,
                        border: OutlineInputBorder(),
                      ),
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: StringsAr.unitSuggestions.map(
                        (suggestion) => ActionChip(
                          label: Text(suggestion),
                          onPressed: () {
                            setState(() {
                              item.unitController.text = suggestion;
                            });
                          },
                        ),
                      ).toList(),
                    ),
                    Text(
                      StringsAr.unitExample,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: ValueKey('item-$index-quantity'),
                            controller: item.quantityController,
                            decoration: const InputDecoration(
                              labelText: StringsAr.quantity,
                              hintText: StringsAr.quantityHint,
                              border: OutlineInputBorder(),
                            ),
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            key: ValueKey('item-$index-price'),
                            controller: item.priceController,
                            decoration: const InputDecoration(
                              labelText: StringsAr.unitPrice,
                              hintText: StringsAr.unitPriceHint,
                              border: OutlineInputBorder(),
                            ),
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${StringsAr.lineTotal}: '
                      '${lineTotal == null ? StringsAr.noPrice : Money.formatPiasters(lineTotal)}',
                      key: ValueKey('item-$index-line-total'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            );
          }),
          OutlinedButton.icon(
            onPressed: () => setState(() => _items.add(_ItemState())),
            icon: const Icon(Icons.add),
            label: Text(StringsAr.addItem),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: StringsAr.note,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.calendar_today),
            title: Text(StringsAr.date),
            subtitle: Text(formatDaynDate(_selectedDate)),
            trailing: TextButton(
              onPressed: _pickDate,
              child: Text(StringsAr.date),
            ),
            onTap: _pickDate,
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    StringsAr.invoiceTotal,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    Money.formatPiasters(_invoiceTotal),
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          BigButton(
            key: const ValueKey('invoice-save'),
            label: StringsAr.save,
            icon: Icons.save,
            onPressed:
                (_saving || _items.isEmpty) ? null : _save,
          ),
          if (_saving) ...[
            const SizedBox(height: 12),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }
}
