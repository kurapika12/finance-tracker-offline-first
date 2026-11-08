import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_tracker/features/insight/presentation/pages/insight_page.dart';
import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/transaction/presentation/providers/transaction_list_provider.dart';

class _FakeTransactionListNotifier extends TransactionListNotifier {
  _FakeTransactionListNotifier(this.items);

  final List<TransactionModel> items;

  @override
  Future<List<TransactionModel>> build() async => items;
}

void main() {
  testWidgets('Analisa tampil dengan filter semua bulan sebagai default', (
    tester,
  ) async {
    final now = DateTime.now();
    final items = [
      TransactionModel()
        ..uuid = 'income-1'
        ..type = TransactionType.income
        ..amount = 1000000
        ..category = 'Gaji'
        ..date = DateTime(now.year, now.month, 5)
        ..createdAt = DateTime(now.year, now.month, 5)
        ..updatedAt = DateTime(now.year, now.month, 5),
      TransactionModel()
        ..uuid = 'expense-1'
        ..type = TransactionType.expense
        ..amount = 200000
        ..category = 'Makanan'
        ..date = DateTime(now.year, now.month, 6)
        ..createdAt = DateTime(now.year, now.month, 6)
        ..updatedAt = DateTime(now.year, now.month, 6),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          transactionListProvider.overrideWith(
            () => _FakeTransactionListNotifier(items),
          ),
        ],
        child: const MaterialApp(home: InsightPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Semua bulan'), findsOneWidget);
    expect(find.text('Rasio pengeluaran'), findsOneWidget);
    expect(find.text('Pemasukan'), findsOneWidget);
    expect(find.text('Pengeluaran'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Saran & insight'), findsOneWidget);
  });
}
