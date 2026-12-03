import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/transfer/data/models/transfer_model.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/data/services/wallet_migration.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_balance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';

import 'isar_test_helper.dart';
import 'legacy_transaction_model.dart';

List<CollectionSchema<dynamic>> get _schemas => const [
  TransactionModelSchema,
  WalletModelSchema,
  TransferModelSchema,
];

WalletModel _wallet({
  required String uuid,
  required String name,
  double initialBalance = 0,
  bool isDefault = false,
}) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.cash
    ..initialBalance = initialBalance
    ..isDefault = isDefault
    ..createdAt = now
    ..updatedAt = now;
}

TransactionModel _tx({
  required String uuid,
  required TransactionType type,
  required double amount,
  required String walletUuid,
  String category = 'Makanan',
}) {
  final now = DateTime(2026, 1, 10);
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

TransferModel _transfer({
  required String uuid,
  required String from,
  required String to,
  required double amount,
  DateTime? date,
}) {
  final now = DateTime(2026, 1, 12);
  return TransferModel()
    ..uuid = uuid
    ..fromWalletUuid = from
    ..toWalletUuid = to
    ..amount = amount
    ..date = date ?? now
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  late TestIsar testIsar;

  setUpAll(() async {
    await initIsarForTest();
  });

  tearDown(() async {
    await testIsar.close();
  });

  Future<void> putWallets(List<WalletModel> wallets) {
    return testIsar.isar.writeTxn(
      () => testIsar.isar.walletModels.putAll(wallets),
    );
  }

  Future<void> putTransactions(List<TransactionModel> list) {
    return testIsar.isar.writeTxn(
      () => testIsar.isar.transactionModels.putAll(list),
    );
  }

  Future<void> putTransfers(List<TransferModel> list) {
    return testIsar.isar.writeTxn(
      () => testIsar.isar.transferModels.putAll(list),
    );
  }

  Future<List<WalletBalance>> currentBalances() async {
    final wallets = await testIsar.isar.walletModels.where().findAll();
    final transactions = await testIsar.isar.transactionModels
        .where()
        .findAll();
    final transfers = await testIsar.isar.transferModels.where().findAll();
    return calculateWalletBalances(wallets, transactions, transfers);
  }

  WalletBalance byUuid(List<WalletBalance> list, String uuid) {
    return list.firstWhere((b) => b.wallet.uuid == uuid);
  }

  group('dampak transaksi pada saldo dompet', () {
    test('pemasukan menambah saldo dompet yang dipilih', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'bsi', name: 'BSI', initialBalance: 200000),
        _wallet(uuid: 'dana', name: 'DANA', initialBalance: 50000),
      ]);
      await putTransactions([
        _tx(
          uuid: 'tx1',
          type: TransactionType.income,
          amount: 1000000,
          walletUuid: 'bsi',
          category: 'Gaji',
        ),
      ]);

      final balances = await currentBalances();

      expect(byUuid(balances, 'bsi').balance, 1200000);
      expect(byUuid(balances, 'bsi').income, 1000000);
      expect(
        byUuid(balances, 'dana').balance,
        50000,
        reason: 'dompet lain tidak terpengaruh',
      );
    });

    test('pengeluaran mengurangi saldo dompet yang dipilih', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'tunai', name: 'Tunai', initialBalance: 200000),
        _wallet(uuid: 'bsi', name: 'BSI', initialBalance: 1000000),
      ]);
      await putTransactions([
        _tx(
          uuid: 'tx1',
          type: TransactionType.expense,
          amount: 50000,
          walletUuid: 'tunai',
        ),
      ]);

      final balances = await currentBalances();

      expect(byUuid(balances, 'tunai').balance, 150000);
      expect(byUuid(balances, 'tunai').expense, 50000);
      expect(byUuid(balances, 'bsi').balance, 1000000);
    });

    test('transaksi satu dompet tidak mengubah saldo dompet lain', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 10000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 20000),
      ]);
      await putTransactions([
        _tx(
          uuid: 'tx1',
          type: TransactionType.income,
          amount: 999999,
          walletUuid: 'a',
        ),
        _tx(
          uuid: 'tx2',
          type: TransactionType.expense,
          amount: 5000,
          walletUuid: 'a',
        ),
      ]);

      final balances = await currentBalances();

      expect(byUuid(balances, 'b').balance, 20000);
      expect(byUuid(balances, 'b').income, 0);
      expect(byUuid(balances, 'b').expense, 0);
      expect(byUuid(balances, 'a').balance, 10000 + 999999 - 5000);
    });

    test('edit transaksi memperbarui saldo dengan benar', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A'),
        _wallet(uuid: 'b', name: 'B'),
      ]);
      final original = _tx(
        uuid: 'tx1',
        type: TransactionType.income,
        amount: 100000,
        walletUuid: 'a',
      );
      await putTransactions([original]);
      expect(byUuid(await currentBalances(), 'a').balance, 100000);

      // Edit nominal + pindah dompet (perilaku form edit transaksi).
      final stored = (await testIsar.isar.transactionModels
          .filter()
          .uuidEqualTo('tx1')
          .findFirst())!;
      stored
        ..amount = 150000
        ..walletUuid = 'b';
      await testIsar.isar.writeTxn(
        () => testIsar.isar.transactionModels.put(stored),
      );

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 0, reason: 'dampak lama hilang');
      expect(
        byUuid(balances, 'b').balance,
        150000,
        reason: 'dampak baru masuk',
      );
    });

    test('hapus transaksi mengembalikan dampaknya pada saldo', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([_wallet(uuid: 'a', name: 'A')]);
      final expense = _tx(
        uuid: 'tx1',
        type: TransactionType.expense,
        amount: 75000,
        walletUuid: 'a',
      );
      await putTransactions([expense]);
      expect(byUuid(await currentBalances(), 'a').balance, -75000);

      final stored = (await testIsar.isar.transactionModels
          .filter()
          .uuidEqualTo('tx1')
          .findFirst())!;
      await testIsar.isar.writeTxn(
        () => testIsar.isar.transactionModels.delete(stored.isarId),
      );

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 0);
      expect(byUuid(balances, 'a').expense, 0);
    });
  });

  group('dampak transfer pada saldo', () {
    test(
      'transfer mengurangi dompet asal dan menambah dompet tujuan',
      () async {
        testIsar = await openTestIsar(schemas: _schemas);
        await putWallets([
          _wallet(uuid: 'bsi', name: 'BSI', initialBalance: 500000),
          _wallet(uuid: 'dana', name: 'DANA', initialBalance: 100000),
        ]);
        await putTransfers([
          _transfer(uuid: 'tr1', from: 'bsi', to: 'dana', amount: 100000),
        ]);

        final balances = await currentBalances();

        expect(
          byUuid(balances, 'bsi').balance,
          400000,
          reason: 'asal berkurang',
        );
        expect(
          byUuid(balances, 'dana').balance,
          200000,
          reason: 'tujuan bertambah',
        );
        expect(byUuid(balances, 'bsi').transferOut, 100000);
        expect(byUuid(balances, 'dana').transferIn, 100000);
      },
    );

    test('transfer tidak mengubah total saldo seluruh dompet', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 300000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 200000),
        _wallet(uuid: 'c', name: 'C', initialBalance: 100000),
      ]);
      await putTransactions([
        _tx(
          uuid: 'tx1',
          type: TransactionType.income,
          amount: 50000,
          walletUuid: 'c',
        ),
      ]);
      final before = calculateTotalWalletBalance(await currentBalances());

      await putTransfers([
        _transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 250000),
        _transfer(uuid: 'tr2', from: 'c', to: 'a', amount: 75000),
      ]);

      final after = calculateTotalWalletBalance(await currentBalances());
      expect(after, before, reason: 'total saldo tidak boleh berubah');
      expect(after, 650000);
    });

    test('transfer tidak dihitung sebagai pemasukan/pengeluaran', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A'),
        _wallet(uuid: 'b', name: 'B'),
      ]);
      await putTransactions([
        _tx(
          uuid: 'tx1',
          type: TransactionType.income,
          amount: 10000,
          walletUuid: 'a',
        ),
      ]);
      await putTransfers([
        _transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 90000),
      ]);

      final balances = await currentBalances();
      final a = byUuid(balances, 'a');
      final b = byUuid(balances, 'b');

      expect(a.income, 10000, reason: 'income hanya dari transaksi');
      expect(a.expense, 0);
      expect(b.income, 0, reason: 'transfer masuk bukan pemasukan');
      expect(b.expense, 0, reason: 'transfer keluar bukan pengeluaran');
      expect(a.balance, -80000);
      expect(b.balance, 90000);
    });

    test('edit transfer memperbarui kedua dompet dengan benar', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 500000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 0),
      ]);
      await putTransfers([
        _transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 100000),
      ]);
      expect(byUuid(await currentBalances(), 'a').balance, 400000);

      final stored = (await testIsar.isar.transferModels
          .filter()
          .uuidEqualTo('tr1')
          .findFirst())!;
      stored.amount = 300000;
      await testIsar.isar.writeTxn(
        () => testIsar.isar.transferModels.put(stored),
      );

      final balances = await currentBalances();
      expect(
        byUuid(balances, 'a').balance,
        200000,
        reason: 'asal ikut berubah',
      );
      expect(
        byUuid(balances, 'b').balance,
        300000,
        reason: 'tujuan ikut berubah',
      );
      expect(calculateTotalWalletBalance(balances), 500000);
    });

    test('hapus transfer mengembalikan saldo kedua dompet', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 500000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 0),
      ]);
      await putTransfers([
        _transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 100000),
      ]);

      final stored = (await testIsar.isar.transferModels
          .filter()
          .uuidEqualTo('tr1')
          .findFirst())!;
      await testIsar.isar.writeTxn(
        () => testIsar.isar.transferModels.delete(stored.isarId),
      );

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 500000);
      expect(byUuid(balances, 'b').balance, 0);
      expect(byUuid(balances, 'a').transferOut, 0);
      expect(byUuid(balances, 'b').transferIn, 0);
    });
  });

  group('data lama + transfer', () {
    test('transaksi lama termigrasi tidak dihitung ganda', () async {
      // 1. DB era sebelum Multi-Wallet (tanpa walletUuid).
      testIsar = await openTestIsar(
        schemas: const [LegacyTransactionModelSchema],
      );
      await testIsar.isar.writeTxn(
        () => testIsar.isar.legacyTransactionModels.putAll([
          LegacyTransactionModel()
            ..uuid = 'old-in'
            ..type = TransactionType.income
            ..amount = 500000
            ..category = 'Gaji'
            ..date = DateTime(2025, 12, 1)
            ..createdAt = DateTime(2025, 12, 1)
            ..updatedAt = DateTime(2025, 12, 1),
          LegacyTransactionModel()
            ..uuid = 'old-out'
            ..type = TransactionType.expense
            ..amount = 200000
            ..category = 'Belanja'
            ..date = DateTime(2025, 12, 2)
            ..createdAt = DateTime(2025, 12, 2)
            ..updatedAt = DateTime(2025, 12, 2),
        ]),
      );

      // 2. Upgrade ke skema M2 lalu migrasi data.
      testIsar = await testIsar.reopen(schemas: _schemas);
      final migrated = await WalletMigration.run(testIsar.isar);
      expect(migrated, 2);

      final balances = await currentBalances();
      final migratedWallet = balances.firstWhere(
        (b) => b.wallet.name == WalletMigration.defaultWalletName,
      );

      expect(
        migratedWallet.wallet.initialBalance,
        0,
        reason: 'saldo awal 0 supaya tidak menggandakan saldo lama',
      );
      expect(migratedWallet.income, 500000);
      expect(migratedWallet.expense, 200000);
      expect(migratedWallet.balance, 300000, reason: 'dihitung tepat sekali');
      expect(
        balances.where(
          (b) => b.wallet.name == WalletMigration.defaultWalletName,
        ),
        hasLength(1),
        reason: 'migrasi tidak membuat dompet ganda',
      );
    });

    test(
      'transfer setelah migrasi tetap menjaga saldo lama 1x hitung',
      () async {
        testIsar = await openTestIsar(
          schemas: const [LegacyTransactionModelSchema],
        );
        await testIsar.isar.writeTxn(
          () => testIsar.isar.legacyTransactionModels.put(
            LegacyTransactionModel()
              ..uuid = 'old-in'
              ..type = TransactionType.income
              ..amount = 400000
              ..category = 'Gaji'
              ..date = DateTime(2025, 12, 1)
              ..createdAt = DateTime(2025, 12, 1)
              ..updatedAt = DateTime(2025, 12, 1),
          ),
        );
        testIsar = await testIsar.reopen(schemas: _schemas);
        await WalletMigration.run(testIsar.isar);

        await putWallets([
          _wallet(uuid: 'kedua', name: 'Kedua', initialBalance: 100000),
        ]);
        final migratedWallet = (await testIsar.isar.walletModels
            .filter()
            .nameEqualTo(WalletMigration.defaultWalletName)
            .findFirst())!;
        await putTransfers([
          _transfer(
            uuid: 'tr1',
            from: migratedWallet.uuid,
            to: 'kedua',
            amount: 150000,
          ),
        ]);

        final balances = await currentBalances();
        final migrated = byUuid(balances, migratedWallet.uuid);
        final kedua = byUuid(balances, 'kedua');

        expect(migrated.wallet.initialBalance, 0);
        expect(migrated.income, 400000, reason: 'pemasukan lama tidak ganda');
        expect(migrated.balance, 250000, reason: '400rb - transfer 150rb');
        expect(kedua.balance, 250000, reason: '100rb awal + 150rb masuk');
        expect(
          calculateTotalWalletBalance(balances),
          500000,
          reason: 'total = 400rb lama + 100rb awal, transfer tak menambah',
        );
      },
    );
  });
}
