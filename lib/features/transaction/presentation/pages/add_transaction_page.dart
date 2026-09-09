import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../data/models/transaction_model.dart';
import '../providers/transaction_list_provider.dart';
import '../../../../core/utils/thousand_separator_formatter.dart';

class AddTransactionPage extends ConsumerStatefulWidget {
  final TransactionModel? existingTransaction;

  const AddTransactionPage({super.key, this.existingTransaction});

  @override
  ConsumerState<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends ConsumerState<AddTransactionPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _categoryController;
  late TransactionType _type;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  bool get _isEditing => widget.existingTransaction != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransaction;
    _amountController = TextEditingController(
      text: existing != null ? _currencyFormat.format(existing.amount) : '',
    );
    _categoryController = TextEditingController(text: existing?.category ?? '');
    _type = existing?.type ?? TransactionType.expense;
  }

  double _parseAmount() {
    return double.parse(_amountController.text.replaceAll('.', ''));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final now = DateTime.now();

    if (_isEditing) {
      final updated = widget.existingTransaction!
        ..type = _type
        ..amount = _parseAmount()
        ..category = _categoryController.text
        ..updatedAt = now;
      await ref
          .read(transactionListProvider.notifier)
          .updateTransaction(updated);
    } else {
      final transaction = TransactionModel()
        ..uuid = const Uuid().v4()
        ..type = _type
        ..amount = _parseAmount()
        ..category = _categoryController.text
        ..date = now
        ..createdAt = now
        ..updatedAt = now;
      await ref.read(transactionListProvider.notifier).add(transaction);
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Transaksi' : 'Tambah Transaksi'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              SegmentedButton<TransactionType>(
                segments: const [
                  ButtonSegment(
                    value: TransactionType.income,
                    label: Text('Pemasukan'),
                  ),
                  ButtonSegment(
                    value: TransactionType.expense,
                    label: Text('Pengeluaran'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (v) => setState(() => _type = v.first),
              ),
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandSeparatorFormatter()],
                decoration: const InputDecoration(labelText: 'Jumlah'),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Jumlah tidak valid' : null,
              ),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(labelText: 'Kategori'),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Kategori wajib diisi' : null,
              ),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _submit, child: const Text('Simpan')),
            ],
          ),
        ),
      ),
    );
  }
}
