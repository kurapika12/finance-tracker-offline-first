import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_balance.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionModel _tx({
  required String uuid,
  required TransactionType type,
  required double amount,
  String? walletUuid,
  String category = 'Makanan',
}) {
  final now = DateTime(2026, 1, 1);
  return TransactionModel()
    ..uuid = uuid
    ..type = type
    ..amount = amount
    ..category = category
    ..walletUuid = walletUuid
    ..date = now
    ..createdAt = now
    ..updatedAt = now;
}

WalletModel _wallet({
  required String uuid,
  required String name,
  double initialBalance = 0,
  bool isDefault = false,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.cash
    ..initialBalance = initialBalance
    ..isDefault = isDefault
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  group('WalletBalance', () {
    test('saldo = saldo awal + pemasukan - pengeluaran', () {
      final wallet = _wallet(uuid: 'w1', name: 'Tunai', initialBalance: 150000);
      final transactions = [
        _tx(
          uuid: 't1',
          type: TransactionType.income,
          amount: 50000,
          walletUuid: 'w1',
        ),
        _tx(
          uuid: 't2',
          type: TransactionType.expense,
          amount: 20000,
          walletUuid: 'w1',
        ),
      ];

      final balance = calculateWalletBalance(wallet, transactions);

      expect(balance.income, 50000);
      expect(balance.expense, 20000);
      expect(balance.balance, 150000 + 50000 - 20000);
    });

    test('saldo awal tidak dihitung sebagai pemasukan', () {
      final wallet = _wallet(
        uuid: 'w1',
        name: 'Tabungan',
        initialBalance: 1000000,
      );
      final balance = calculateWalletBalance(wallet, const []);

      expect(balance.income, 0, reason: 'saldo awal bukan pemasukan');
      expect(balance.expense, 0);
      expect(balance.balance, 1000000);
    });

    test('saldo awal 0 tidak mengubah rumus', () {
      final wallet = _wallet(uuid: 'w1', name: 'Bank');
      final transactions = [
        _tx(
          uuid: 't1',
          type: TransactionType.income,
          amount: 300000,
          walletUuid: 'w1',
        ),
        _tx(
          uuid: 't2',
          type: TransactionType.expense,
          amount: 100000,
          walletUuid: 'w1',
        ),
      ];

      final balance = calculateWalletBalance(wallet, transactions);
      expect(balance.balance, 200000);
    });

    test('transaksi dompet lain tidak ikut dihitung', () {
      final walletA = _wallet(uuid: 'wA', name: 'A', initialBalance: 10000);
      final transactions = [
        _tx(
          uuid: 't1',
          type: TransactionType.income,
          amount: 100000,
          walletUuid: 'wA',
        ),
        _tx(
          uuid: 't2',
          type: TransactionType.income,
          amount: 999999,
          walletUuid: 'wB',
        ),
        _tx(
          uuid: 't3',
          type: TransactionType.expense,
          amount: 5000,
          walletUuid: 'wB',
        ),
        _tx(uuid: 't4', type: TransactionType.expense, amount: 4000),
      ];

      final balance = calculateWalletBalance(walletA, transactions);

      expect(balance.income, 100000);
      expect(balance.expense, 0);
      expect(balance.balance, 110000);
    });

    test('total saldo semua dompet dijumlahkan per dompet', () {
      final wallets = [
        _wallet(uuid: 'w1', name: 'Tunai', initialBalance: 10000),
        _wallet(uuid: 'w2', name: 'Bank', initialBalance: 200000),
      ];
      final transactions = [
        _tx(
          uuid: 't1',
          type: TransactionType.income,
          amount: 5000,
          walletUuid: 'w1',
        ),
        _tx(
          uuid: 't2',
          type: TransactionType.expense,
          amount: 30000,
          walletUuid: 'w2',
        ),
      ];

      final balances = calculateWalletBalances(wallets, transactions);

      expect(balances, hasLength(2));
      expect(balances[0].balance, 15000);
      expect(balances[1].balance, 170000);
      expect(calculateTotalWalletBalance(balances), 185000);
    });

    test('total saldo ikut menghitung dompet arsip (M5)', () {
      final wallets = [
        _wallet(uuid: 'w1', name: 'Tunai', initialBalance: 100000),
        _wallet(
          uuid: 'w2',
          name: 'Arsip',
          initialBalance: 20000,
          isArchived: true,
        ),
      ];

      final balances = calculateWalletBalances(wallets, const []);

      // Arsip hanya menyembunyikan dari daftar aktif — uangnya tetap ada
      // dan wajib ikut jumlah "Total saldo" di Dashboard.
      expect(calculateTotalWalletBalance(balances), 120000);
    });
  });
}
