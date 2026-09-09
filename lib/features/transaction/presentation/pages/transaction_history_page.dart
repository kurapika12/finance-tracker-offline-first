import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../data/models/transaction_model.dart';
import '../providers/transaction_list_provider.dart';
import 'add_transaction_page.dart';

class TransactionHistoryPage extends ConsumerWidget {
  const TransactionHistoryPage({super.key});

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  double _calculateBalance(List<TransactionModel> transactions) {
    return transactions.fold<double>(
      0,
      (sum, t) =>
          sum + (t.type == TransactionType.income ? t.amount : -t.amount),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactionsAsync = ref.watch(transactionListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Finance Tracker')),
      body: transactionsAsync.when(
        data: (transactions) {
          final balance = _calculateBalance(transactions);
          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  'Saldo: Rp${_currencyFormat.format(balance)}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: transactions.isEmpty
                    ? const Center(child: Text('Belum ada transaksi'))
                    : ListView.builder(
                        itemCount: transactions.length,
                        itemBuilder: (context, index) {
                          final t = transactions[index];
                          final isIncome = t.type == TransactionType.income;
                          return Dismissible(
                            key: Key(t.uuid),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: Colors.red,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              child: const Icon(
                                Icons.delete,
                                color: Colors.white,
                              ),
                            ),
                            onDismissed: (_) {
                              ref
                                  .read(transactionListProvider.notifier)
                                  .delete(t.uuid);
                            },
                            child: ListTile(
                              title: Text(t.category),
                              subtitle: Text(t.date.toString().split(' ')[0]),
                              trailing: Text(
                                '${isIncome ? '+' : '-'}Rp${_currencyFormat.format(t.amount)}',
                                style: TextStyle(
                                  color: isIncome ? Colors.green : Colors.red,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AddTransactionPage(
                                    existingTransaction: t,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddTransactionPage()),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}
