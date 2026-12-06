import 'package:finance_tracker/core/network/connectivity_provider.dart';
import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/domain/debt_status.dart';
import 'package:finance_tracker/features/debt/presentation/providers/debt_summary_provider.dart';
import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/transaction/presentation/pages/transaction_history_page.dart';
import 'package:finance_tracker/features/transaction/presentation/providers/transaction_list_provider.dart';
import 'package:finance_tracker/features/transfer/data/models/transfer_model.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_balance.dart';
import 'package:finance_tracker/features/wallet/presentation/providers/wallet_balances_provider.dart';
import 'package:finance_tracker/features/wallet/presentation/providers/wallet_list_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTransactionListNotifier extends TransactionListNotifier {
  _FakeTransactionListNotifier(this.items);

  final List<TransactionModel> items;

  @override
  Future<List<TransactionModel>> build() async => items;
}

class _FakeWalletListNotifier extends WalletListNotifier {
  _FakeWalletListNotifier(this.items);

  final List<WalletModel> items;

  @override
  Future<List<WalletModel>> build() async => items;
}

WalletModel _wallet(
  String uuid,
  String name, {
  double initialBalance = 0,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.bank
    ..initialBalance = initialBalance
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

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
    ..walletUuid = 'w1'
    ..createdAt = date
    ..updatedAt = date;
}

TransferModel _transfer({
  required String uuid,
  required double amount,
  required DateTime date,
}) {
  return TransferModel()
    ..uuid = uuid
    ..fromWalletUuid = 'w1'
    ..toWalletUuid = 'w2'
    ..amount = amount
    ..date = date
    ..createdAt = date
    ..updatedAt = date;
}

DebtRecord _debt({
  required String uuid,
  required DebtType type,
  required double initialAmount,
  required String walletUuid,
}) {
  final now = DateTime(2026, 1, 1);
  return DebtRecord()
    ..uuid = uuid
    ..type = type
    ..personName = 'Orang'
    ..initialAmount = initialAmount
    ..borrowedAt = now
    ..mode = DebtRecordMode.linkedWallet
    ..walletUuid = walletUuid
    ..createdAt = now
    ..updatedAt = now;
}

DebtPayment _payment({
  required String uuid,
  required String debtRecordUuid,
  required double amount,
  required String walletUuid,
}) {
  final now = DateTime(2026, 2, 1);
  return DebtPayment()
    ..uuid = uuid
    ..debtRecordUuid = debtRecordUuid
    ..amount = amount
    ..date = now
    ..mode = DebtPaymentMode.linkedWallet
    ..walletUuid = walletUuid
    ..createdAt = now
    ..updatedAt = now;
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  required List<TransactionModel> transactions,
  required List<WalletModel> wallets,
  List<TransferModel> transfers = const [],
  List<DebtRecord> debts = const [],
  List<DebtPayment> payments = const [],
  AsyncValue<DebtSummary>? debtSummary,
  AsyncValue<List<WalletBalance>>? balances,
}) async {
  final resolvedBalances =
      balances ??
      AsyncValue.data(
        calculateWalletBalances(
          wallets,
          transactions,
          transfers,
          debts,
          payments,
        ),
      );
  final resolvedSummary =
      debtSummary ??
      AsyncValue.data(summarizeDebts(debts, buildPaidTotals(payments)));

  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        transactionListProvider.overrideWith(
          () => _FakeTransactionListNotifier(transactions),
        ),
        walletListProvider.overrideWith(() => _FakeWalletListNotifier(wallets)),
        walletBalancesProvider.overrideWith((ref) => resolvedBalances),
        debtSummaryProvider.overrideWith((ref) => resolvedSummary),
        isOnlineProvider.overrideWith((ref) => Stream<bool>.value(true)),
      ],
      child: const MaterialApp(home: TransactionHistoryPage()),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pastikan chip periode terlihat (bisa tergulir ke luar viewport
/// horizontal) sebelum ditap.
Future<void> _tapPeriodChip(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final lastDayPrevMonth = DateTime(
    now.year,
    now.month,
    1,
  ).subtract(const Duration(days: 1));
  final tenDaysAgo = today.subtract(const Duration(days: 10));

  final baseWallets = [
    _wallet('w1', 'Tunai', initialBalance: 100000),
    _wallet('w2', 'Bank', initialBalance: 50000),
    _wallet('w3', 'Arsip', initialBalance: 20000, isArchived: true),
  ];

  testWidgets('total saldo = penjumlahan saldo seluruh dompet (termasuk '
      'arsip)', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: baseWallets,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 30000,
          category: 'Gaji',
          date: today,
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 10000,
          category: 'Makanan',
          date: today,
        ),
      ],
    );

    // w1 = 100k+30k, w2 = 50k−10k, w3 (arsip) = 20k → total 190.000.
    expect(find.text('Total saldo'), findsOneWidget);
    expect(find.text('Rp190.000'), findsWidgets);
    expect(find.text('Total saldo seluruh dompet'), findsOneWidget);
    expect(find.text('Termasuk Rp20.000 dari dompet arsip.'), findsOneWidget);
  });

  testWidgets('ringkasan dompet menampilkan daftar aktif, menyembunyikan '
      'arsip', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: baseWallets,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 30000,
          category: 'Gaji',
          date: today,
        ),
      ],
    );

    expect(find.text('Ringkasan dompet'), findsOneWidget);
    expect(find.text('Tunai'), findsOneWidget);
    expect(find.text('Bank'), findsOneWidget);
    // Dompet arsip tidak ditampilkan sebagai dompet aktif.
    expect(find.text('Arsip'), findsNothing);
    expect(find.text('Lihat semua'), findsOneWidget);
  });

  testWidgets('transfer tidak mengubah total saldo dan tidak masuk '
      'statistik income/expense', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: baseWallets,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 30000,
          category: 'Gaji',
          date: today,
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 10000,
          category: 'Makanan',
          date: today,
        ),
      ],
      transfers: [_transfer(uuid: 't1', amount: 50000, date: today)],
    );

    // Transfer w1→w2 memindahkan saldo antar dompet, total tetap 190.000.
    expect(find.text('Rp190.000'), findsWidgets);
    // Statistik Masuk/Keluar hanya dari transaksi — bukan transfer.
    expect(find.text('Rp30.000'), findsOneWidget);
    expect(find.text('Rp10.000'), findsOneWidget);
    // w1 = 100k+30k−10k−50k = 70k; w2 = 50k+50k = 100k.
    expect(find.text('Rp70.000'), findsOneWidget);
    expect(find.text('Rp100.000'), findsOneWidget);
  });

  testWidgets('pembayaran utang tidak dihitung sebagai pengeluaran dan '
      'pembayaran piutang bukan pemasukan', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: baseWallets,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 30000,
          category: 'Gaji',
          date: today,
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 15000,
          category: 'Makanan',
          date: today,
        ),
      ],
      debts: [
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 100000,
          walletUuid: 'w1',
        ),
        _debt(
          uuid: 'r1',
          type: DebtType.receivable,
          initialAmount: 90000,
          walletUuid: 'w2',
        ),
      ],
      payments: [
        _payment(
          uuid: 'p1',
          debtRecordUuid: 'd1',
          amount: 40000,
          walletUuid: 'w1',
        ),
        _payment(
          uuid: 'p2',
          debtRecordUuid: 'r1',
          amount: 50000,
          walletUuid: 'w2',
        ),
      ],
    );

    // Masuk/Keluar tetap murni transaksi: 30.000 / 15.000 — pembayaran
    // tidak pernah muncul di kartu Masuk/Keluar.
    expect(find.text('Rp30.000'), findsOneWidget);
    expect(find.text('Rp15.000'), findsOneWidget);

    // Saldo tetap memakai kalkulasi dompet (pembayaran linked ikut
    // terhitung): w1 = 100k+30k−15k+100k−40k = 175k;
    // w2 = 50k−90k+50k = 10k; w3 = 20k → total 205.000.
    expect(find.text('Rp205.000'), findsWidgets);
    expect(find.text('Rp10.000'), findsOneWidget); // saldo w2 setelah paymentIn

    // Sisa kewajiban setelah pembayaran — bukan nominal awal.
    expect(find.text('Rp60.000'), findsOneWidget); // sisa utang 100k−40k
    expect(find.text('Rp40.000'), findsOneWidget); // sisa piutang 90k−50k
  });

  testWidgets('ringkasan utang/piutang menampilkan sisa setelah semua '
      'pembayaran dan jumlah catatan belum lunas', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: [_wallet('w1', 'Tunai', initialBalance: 0)],
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 10000,
          category: 'Gaji',
          date: today,
        ),
      ],
      debts: [
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 100000,
          walletUuid: 'w1',
        ),
        _debt(
          uuid: 'd2',
          type: DebtType.debt,
          initialAmount: 50000,
          walletUuid: 'w1',
        ),
      ],
      payments: [
        _payment(
          uuid: 'p1',
          debtRecordUuid: 'd1',
          amount: 40000,
          walletUuid: 'w1',
        ),
      ],
    );

    expect(find.text('Utang & piutang berjalan'), findsOneWidget);
    expect(find.text('Sisa utang dibayar'), findsOneWidget);
    // 100k−40k + 50k = 110.000 — bukan nominal awal 150.000.
    expect(find.text('Rp110.000'), findsOneWidget);
    expect(find.text('2 catatan belum lunas'), findsOneWidget);
    expect(find.text('Sisa piutang diterima'), findsOneWidget);
    expect(find.text('0 catatan belum lunas'), findsOneWidget);
  });

  testWidgets('filter periode membatasi statistik & daftar (hari ini vs '
      'bulan lalu)', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: [
        // Saldo awal sengaja berbeda dari semua nominal transaksi agar
        // "Total saldo" tidak pernah tabrakan dengan angka Masuk/Keluar.
        _wallet('w1', 'Tunai', initialBalance: 1000000),
      ],
      transactions: [
        _tx(
          uuid: 'i-today',
          type: TransactionType.income,
          amount: 50000,
          category: 'Bonus',
          date: today,
        ),
        _tx(
          uuid: 'i-prev',
          type: TransactionType.income,
          amount: 70000,
          category: 'Gaji',
          date: lastDayPrevMonth,
        ),
      ],
    );

    // Default "Semua waktu" memuat kedua transaksi.
    expect(find.text('Rp120.000'), findsOneWidget);

    await _tapPeriodChip(tester, 'Hari ini');
    expect(find.text('Rp50.000'), findsOneWidget);
    expect(find.text('Rp120.000'), findsNothing);

    await _tapPeriodChip(tester, 'Bulan lalu');
    expect(find.text('Rp70.000'), findsOneWidget);
    expect(find.text('Rp50.000'), findsNothing);

    await _tapPeriodChip(tester, 'Bulan ini');
    expect(find.text('Rp50.000'), findsOneWidget);

    await _tapPeriodChip(tester, 'Semua waktu');
    expect(find.text('Rp120.000'), findsOneWidget);
  });

  testWidgets('filter "7 hari terakhir" mengecualikan transaksi lama', (
    tester,
  ) async {
    await _pumpDashboard(
      tester,
      wallets: [_wallet('w1', 'Tunai', initialBalance: 1000000)],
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
          date: tenDaysAgo,
        ),
      ],
    );

    expect(find.text('Rp120.000'), findsOneWidget);

    await _tapPeriodChip(tester, '7 hari terakhir');
    expect(find.text('Rp50.000'), findsOneWidget);
    expect(find.text('Rp120.000'), findsNothing);
    expect(find.text('Rp70.000'), findsNothing);
  });

  testWidgets('empty state saat belum ada transaksi', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: [_wallet('w1', 'Tunai', initialBalance: 5000)],
      transactions: const [],
    );

    expect(find.text('Belum ada transaksi'), findsOneWidget);
    expect(find.text('Total saldo'), findsOneWidget);
    expect(find.text('Rp5.000'), findsWidgets);
  });

  testWidgets('empty state periode + tombol kembali ke semua waktu', (
    tester,
  ) async {
    await _pumpDashboard(
      tester,
      wallets: [_wallet('w1', 'Tunai', initialBalance: 1000000)],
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

    expect(find.text('Rp70.000'), findsOneWidget);

    await _tapPeriodChip(tester, 'Hari ini');

    expect(
      find.text('Tidak ada transaksi pada periode "Hari ini".'),
      findsOneWidget,
    );
    expect(find.text('Tampilkan semua waktu'), findsOneWidget);

    await tester.tap(find.text('Tampilkan semua waktu'));
    await tester.pumpAndSettle();
    expect(find.text('Rp70.000'), findsOneWidget);
  });

  testWidgets('data historis tetap terbaca pada semua waktu', (tester) async {
    await _pumpDashboard(
      tester,
      wallets: [_wallet('w1', 'Tunai', initialBalance: 1000000)],
      transactions: [
        _tx(
          uuid: 'i-2020',
          type: TransactionType.income,
          amount: 90000,
          category: 'Gaji',
          date: DateTime(2020, 5, 15),
        ),
      ],
    );

    expect(find.text('Rp90.000'), findsOneWidget);
    expect(find.text('Total saldo'), findsOneWidget);
  });

  testWidgets('saldo gagal dimuat menampilkan error, bukan angka palsu', (
    tester,
  ) async {
    await _pumpDashboard(
      tester,
      wallets: baseWallets,
      transactions: [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 30000,
          category: 'Gaji',
          date: today,
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 10000,
          category: 'Makanan',
          date: today,
        ),
      ],
      balances: AsyncValue<List<WalletBalance>>.error(
        Exception('database rusak'),
        StackTrace.current,
      ),
    );

    expect(find.text('Saldo gagal dimuat.'), findsOneWidget);
    expect(find.text('Daftar dompet gagal dimuat.'), findsOneWidget);
    expect(find.text('Rp190.000'), findsNothing);
    expect(find.text('Rp80.000'), findsNothing);
  });
}
