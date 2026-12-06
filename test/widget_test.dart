import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finance_tracker/features/debt/domain/debt_status.dart';
import 'package:finance_tracker/features/debt/presentation/providers/debt_summary_provider.dart';
import 'package:finance_tracker/features/insight/presentation/pages/insight_page.dart';
import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/transaction/presentation/providers/transaction_list_provider.dart';

class _FakeTransactionListNotifier extends TransactionListNotifier {
  _FakeTransactionListNotifier(this.items);

  final List<TransactionModel> items;

  @override
  Future<List<TransactionModel>> build() async => items;
}

const _emptyDebtSummary = DebtSummary(
  activeDebtCount: 0,
  activeReceivableCount: 0,
  unpaidDebtCount: 0,
  unpaidReceivableCount: 0,
  totalDebtRemaining: 0,
  totalReceivableRemaining: 0,
);

TransactionModel _tx({
  required String uuid,
  required TransactionType type,
  required double amount,
  required String category,
  required DateTime date,
}) {
  return TransactionModel()
    ..uuid = uuid
    ..type = type
    ..amount = amount
    ..category = category
    ..date = date
    ..createdAt = date
    ..updatedAt = date;
}

Future<void> _pumpInsight(
  WidgetTester tester, {
  required List<TransactionModel> transactions,
  DebtSummary debtSummary = _emptyDebtSummary,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        transactionListProvider.overrideWith(
          () => _FakeTransactionListNotifier(transactions),
        ),
        debtSummaryProvider.overrideWith((ref) => AsyncValue.data(debtSummary)),
      ],
      child: const MaterialApp(home: InsightPage()),
    ),
  );
  await tester.pumpAndSettle();
}

/// Gulir ListView luar sampai [finder] terlihat (maksimal [maxScrolls]).
Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  int maxScrolls = 10,
}) async {
  for (var i = 0; i < maxScrolls; i++) {
    if (tester.any(finder)) return;
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  testWidgets('Analisa menampilkan ringkasan dengan filter "Semua waktu" '
      'sebagai default', (tester) async {
    await _pumpInsight(
      tester,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 1000000,
          category: 'Gaji',
          date: DateTime(now.year, now.month, 5),
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 200000,
          category: 'Makanan',
          date: DateTime(now.year, now.month, 6),
        ),
      ],
    );

    expect(find.text('Semua waktu'), findsOneWidget);
    expect(find.text('Rasio pengeluaran'), findsOneWidget);
    expect(find.text('Sehat'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);
    expect(find.text('Pemasukan'), findsOneWidget);
    expect(find.text('Pengeluaran'), findsOneWidget);
    expect(find.text('Selisih pemasukan − pengeluaran'), findsOneWidget);
    expect(find.text('+ Rp800.000'), findsOneWidget);
    expect(find.text('Rp1.000.000'), findsWidgets);
    expect(find.text('Rp200.000'), findsWidgets);

    // Periode "Semua waktu" tidak punya periode pendahulu.
    await _scrollTo(tester, find.text('Saran & insight'));
    expect(find.text('Dibanding periode sebelumnya'), findsNothing);
    expect(find.text('Tren'), findsOneWidget);
    expect(find.text('Kategori pengeluaran teratas'), findsOneWidget);
    expect(find.text('Kategori pemasukan teratas'), findsOneWidget);
    expect(find.text('Makanan'), findsOneWidget);
    expect(find.text('Gaji'), findsOneWidget);
    expect(find.text('Saran & insight'), findsOneWidget);
    expect(find.text('Utang & piutang berjalan'), findsOneWidget);
  });

  testWidgets('filter periode pada Analisa mengubah angka pemasukan', (
    tester,
  ) async {
    await _pumpInsight(
      tester,
      transactions: [
        _tx(
          uuid: 'i-today',
          type: TransactionType.income,
          amount: 50000,
          category: 'Bonus',
          date: today,
        ),
        _tx(
          uuid: 'i-old',
          type: TransactionType.income,
          amount: 70000,
          category: 'Gaji',
          date: today.subtract(const Duration(days: 40)),
        ),
      ],
    );

    expect(find.text('Rp120.000'), findsWidgets);

    await tester.tap(find.text('Hari ini'));
    await tester.pumpAndSettle();

    expect(find.text('Rp50.000'), findsWidgets);
    expect(find.text('Rp120.000'), findsNothing);
    expect(find.text('Rp70.000'), findsNothing);
    expect(
      find.text('Belum ada pengeluaran pada periode ini.'),
      findsOneWidget,
    );
  });

  testWidgets('rasio aman saat pemasukan nol — tanpa NaN/Infinity', (
    tester,
  ) async {
    await _pumpInsight(
      tester,
      transactions: [
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 40000,
          category: 'Makanan',
          date: today,
        ),
      ],
    );

    expect(find.text('Belum ada pemasukan'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    expect(find.text('NaN'), findsNothing);
    expect(find.textContaining('Infinity'), findsNothing);
    expect(find.text('Defisit Rp40.000'), findsOneWidget);
  });

  testWidgets('empty state saat belum ada transaksi sama sekali', (
    tester,
  ) async {
    await _pumpInsight(tester, transactions: const []);

    expect(find.text('Belum ada data untuk dianalisa'), findsOneWidget);
    expect(find.text('Semua waktu'), findsNothing);
  });

  testWidgets('empty state periode + tombol kembali ke semua waktu', (
    tester,
  ) async {
    await _pumpInsight(
      tester,
      transactions: [
        _tx(
          uuid: 'i-old',
          type: TransactionType.income,
          amount: 70000,
          category: 'Gaji',
          date: today.subtract(const Duration(days: 40)),
        ),
      ],
    );

    expect(find.text('Rp70.000'), findsWidgets);

    await tester.tap(find.text('Hari ini'));
    await tester.pumpAndSettle();

    expect(find.text('Tidak ada transaksi pada periode ini'), findsOneWidget);
    expect(find.text('Tampilkan semua waktu'), findsOneWidget);

    await tester.tap(find.text('Tampilkan semua waktu'));
    await tester.pumpAndSettle();
    expect(find.text('Rp70.000'), findsWidgets);
  });

  testWidgets('kartu tren perbandingan tampil untuk periode berbatas, '
      'sembunyi untuk semua waktu', (tester) async {
    await _pumpInsight(
      tester,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 100000,
          category: 'Gaji',
          date: today,
        ),
      ],
    );

    // "Semua waktu" tidak punya periode pendahulu.
    expect(find.text('Dibanding periode sebelumnya'), findsNothing);

    await tester.tap(find.text('Bulan ini'));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('Dibanding periode sebelumnya'));
    expect(find.text('Dibanding periode sebelumnya'), findsOneWidget);
    expect(find.text('Pemasukan'), findsWidgets);
    expect(find.text('Pengeluaran'), findsWidgets);
  });

  testWidgets('ringkasan utang menampilkan sisa setelah pembayaran', (
    tester,
  ) async {
    await _pumpInsight(
      tester,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 100000,
          category: 'Gaji',
          date: today,
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 20000,
          category: 'Makanan',
          date: today,
        ),
      ],
      debtSummary: const DebtSummary(
        activeDebtCount: 2,
        activeReceivableCount: 1,
        unpaidDebtCount: 1,
        unpaidReceivableCount: 0,
        totalDebtRemaining: 60000,
        totalReceivableRemaining: 0,
      ),
    );

    await _scrollTo(tester, find.text('Sisa utang dibayar'));
    expect(find.text('Utang & piutang berjalan'), findsOneWidget);
    expect(find.text('Sisa utang dibayar'), findsOneWidget);
    expect(find.text('Rp60.000'), findsOneWidget);
    expect(find.text('1 catatan belum lunas'), findsOneWidget);
    expect(find.text('Sisa piutang diterima'), findsOneWidget);
    expect(find.text('0 catatan belum lunas'), findsOneWidget);
  });
}
