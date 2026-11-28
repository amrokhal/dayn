import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/money.dart';
import '../../domain/usecases/record_payment_usecase.dart';
import '../../l10n/strings_ar.dart';
import '../providers/providers.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

/// تسجيل دفعة (المسار `/customers/:id/payment/new`).
class RecordPaymentScreen extends ConsumerStatefulWidget {
  final String customerId;

  const RecordPaymentScreen({super.key, required this.customerId});

  @override
  ConsumerState<RecordPaymentScreen> createState() =>
      _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends ConsumerState<RecordPaymentScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  var _saving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _poundsText(int piasters) {
    final pounds = piasters / 100;
    return pounds % 1 == 0
        ? pounds.toInt().toString()
        : pounds.toString();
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

  Future<void> _save(int currentBalancePiasters) async {
    if (_saving) return;
    final amount = parsePoundsToPiasters(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _errorMessage = StringsAr.errorInvalidAmount);
      return;
    }
    if (amount > currentBalancePiasters) {
      setState(
        () => _errorMessage = StringsAr.errorPaymentExceedsBalance,
      );
      return;
    }
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await ref.read(recordPaymentUseCaseProvider).call(
            RecordPaymentInput(
              customerId: widget.customerId,
              amountPiasters: amount,
              occurredAt: _selectedDate,
              note: _noteController.text.trim().isEmpty
                  ? null
                  : _noteController.text.trim(),
            ),
          );
      bumpRefreshTick(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(StringsAr.paymentSaved)),
      );
      Navigator.of(context).pop();
    } on InsufficientBalanceException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } on DaynException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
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
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(StringsAr.recordPayment)),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: StringsAr.errorLoading,
          onRetry: () =>
              ref.invalidate(customerDetailProvider(widget.customerId)),
        ),
        data: (data) {
          final balance = data.balancePiasters;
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
                        StringsAr.currentBalance,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        Money.formatPiasters(balance),
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: balance > 0
                              ? theme.colorScheme.error
                              : Colors.green.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('payment-amount'),
                controller: _amountController,
                decoration: const InputDecoration(
                  labelText: StringsAr.amountPounds,
                  hintText: StringsAr.amountHint,
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  if (_errorMessage != null) {
                    setState(() => _errorMessage = null);
                  }
                },
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  key: const ValueKey('payment-error'),
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 16,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: balance <= 0
                    ? null
                    : () {
                        setState(() {
                          _amountController.text = _poundsText(balance);
                          _errorMessage = null;
                        });
                      },
                icon: const Icon(Icons.payments),
                label: Text(StringsAr.payFull),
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
              BigButton(
                label: StringsAr.save,
                icon: Icons.save,
                onPressed: _saving ? null : () => _save(balance),
              ),
              if (_saving) ...[
                const SizedBox(height: 12),
                const Center(child: CircularProgressIndicator()),
              ],
            ],
          );
        },
      ),
    );
  }
}
