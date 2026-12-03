import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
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
  DebtRecordSchema,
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
}) {
  final now = DateTime(2026, 1, 12);
  return TransferModel()
    ..uuid = uuid
    ..fromWalletUuid = from
    ..toWalletUuid = to
    ..amount = amount
    ..date = now
    ..createdAt = now
    ..updatedAt = now;
}

DebtRecord _debt({
  required String uuid,
  required DebtType type,
  required double initialAmount,
  DebtRecordMode mode = DebtRecordMode.linkedWallet,
  String? walletUuid,
  bool isArchived = false,
  String personName = 'Budi',
}) {
  final now = DateTime(2026, 1, 15);
  return DebtRecord()
    ..uuid = uuid
    ..type = type
    ..personName = personName
    ..initialAmount = initialAmount
    ..borrowedAt = now
    ..mode = mode
    ..walletUuid = walletUuid
    ..isArchived = isArchived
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

  Future<void> putDebts(List<DebtRecord> list) {
    return testIsar.isar.writeTxn(() => testIsar.isar.debtRecords.putAll(list));
  }

  Future<List<WalletBalance>> currentBalances() async {
    final wallets = await testIsar.isar.walletModels.where().findAll();
    final transactions = await testIsar.isar.transactionModels
        .where()
        .findAll();
    final transfers = await testIsar.isar.transferModels.where().findAll();
    final debts = await testIsar.isar.debtRecords.where().findAll();
    return calculateWalletBalances(wallets, transactions, transfers, debts);
  }

  WalletBalance byUuid(List<WalletBalance> list, String uuid) {
    return list.firstWhere((b) => b.wallet.uuid == uuid);
  }

  group('dampak utang/piutang terhubung pada saldo', () {
    test('debt terhubung menambah saldo dompet penerima', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'tunai', name: 'Tunai', initialBalance: 100000),
        _wallet(uuid: 'bsi', name: 'BSI', initialBalance: 500000),
      ]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 200000,
          walletUuid: 'tunai',
        ),
      ]);

      final balances = await currentBalances();

      expect(byUuid(balances, 'tunai').balance, 300000);
      expect(byUuid(balances, 'tunai').debtIn, 200000);
      expect(
        byUuid(balances, 'bsi').balance,
        500000,
        reason: 'dompet lain tidak terpengaruh',
      );
    });

    test('receivable terhubung mengurangi saldo dompet sumber', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'bsi', name: 'BSI', initialBalance: 500000),
        _wallet(uuid: 'tunai', name: 'Tunai', initialBalance: 50000),
      ]);
      await putDebts([
        _debt(
          uuid: 'r1',
          type: DebtType.receivable,
          initialAmount: 150000,
          walletUuid: 'bsi',
        ),
      ]);

      final balances = await currentBalances();

      expect(byUuid(balances, 'bsi').balance, 350000);
      expect(byUuid(balances, 'bsi').debtOut, 150000);
      expect(byUuid(balances, 'tunai').balance, 50000);
    });

    test('catatan tanpa dompet tidak mengubah saldo', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([_wallet(uuid: 'a', name: 'A', initialBalance: 100000)]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 500000,
          mode: DebtRecordMode.unlinkedWallet,
          walletUuid: null,
        ),
        _debt(
          uuid: 'r1',
          type: DebtType.receivable,
          initialAmount: 900000,
          mode: DebtRecordMode.unlinkedWallet,
          walletUuid: null,
        ),
      ]);

      final balances = await currentBalances();
      final a = byUuid(balances, 'a');

      expect(a.balance, 100000);
      expect(a.debtIn, 0);
      expect(a.debtOut, 0);
      expect(a.income, 0);
      expect(a.expense, 0);
    });

    test('arsip tidak menghilangkan histori maupun dampak saldo', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([_wallet(uuid: 'a', name: 'A', initialBalance: 0)]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 100000,
          walletUuid: 'a',
          isArchived: true,
        ),
      ]);

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 100000);
      expect(
        await testIsar.isar.debtRecords.where().findAll(),
        hasLength(1),
        reason: 'arsip tidak menghapus catatan',
      );
    });

    test('edit catatan memperbarui dampak saldo secara konsisten', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A'),
        _wallet(uuid: 'b', name: 'B'),
      ]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.receivable,
          initialAmount: 100000,
          walletUuid: 'a',
        ),
      ]);
      expect(byUuid(await currentBalances(), 'a').balance, -100000);

      // Edit nominal + pindah dompet + ganti ke tanpa dompet, satu per satu.
      final stored = (await testIsar.isar.debtRecords
          .filter()
          .uuidEqualTo('d1')
          .findFirst())!;
      stored.initialAmount = 150000;
      await testIsar.isar.writeTxn(() => testIsar.isar.debtRecords.put(stored));
      var balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, -150000);

      stored.walletUuid = 'b';
      await testIsar.isar.writeTxn(() => testIsar.isar.debtRecords.put(stored));
      balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 0, reason: 'dampak lama hilang');
      expect(
        byUuid(balances, 'b').balance,
        -150000,
        reason: 'dampak baru masuk',
      );

      stored
        ..mode = DebtRecordMode.unlinkedWallet
        ..walletUuid = null;
      await testIsar.isar.writeTxn(() => testIsar.isar.debtRecords.put(stored));
      balances = await currentBalances();
      expect(byUuid(balances, 'b').balance, 0, reason: 'tanpa dompet = nol');
      expect(byUuid(balances, 'b').debtOut, 0);
    });

    test('utang & piutang tidak dihitung pemasukan/pengeluaran', () async {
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
        _tx(
          uuid: 'tx2',
          type: TransactionType.expense,
          amount: 4000,
          walletUuid: 'a',
        ),
      ]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 500000,
          walletUuid: 'a',
        ),
        _debt(
          uuid: 'r1',
          type: DebtType.receivable,
          initialAmount: 200000,
          walletUuid: 'b',
        ),
      ]);

      final balances = await currentBalances();
      final a = byUuid(balances, 'a');
      final b = byUuid(balances, 'b');

      expect(a.income, 10000, reason: 'income hanya dari transaksi');
      expect(a.expense, 4000, reason: 'expense hanya dari transaksi');
      expect(b.income, 0);
      expect(b.expense, 0);
      expect(a.balance, 10000 - 4000 + 500000, reason: 'utang menambah saldo');
      expect(b.balance, -200000, reason: 'piutang mengurangi saldo');
      expect(calculateTotalWalletBalance(balances), 506000 - 200000);
    });
  });

  group('integrasi dengan data M1/M2', () {
    test(
      'transaksi + transfer + utang/piutang saling tidak mengganggu',
      () async {
        testIsar = await openTestIsar(schemas: _schemas);
        await putWallets([
          _wallet(uuid: 'a', name: 'A', initialBalance: 100000),
          _wallet(uuid: 'b', name: 'B', initialBalance: 200000),
        ]);
        await putTransactions([
          _tx(
            uuid: 'tx1',
            type: TransactionType.income,
            amount: 50000,
            walletUuid: 'a',
            category: 'Gaji',
          ),
          _tx(
            uuid: 'tx2',
            type: TransactionType.expense,
            amount: 20000,
            walletUuid: 'b',
          ),
        ]);
        await putTransfers([
          _transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 30000),
        ]);
        await putDebts([
          _debt(
            uuid: 'd1',
            type: DebtType.debt,
            initialAmount: 70000,
            walletUuid: 'b',
          ),
          _debt(
            uuid: 'r1',
            type: DebtType.receivable,
            initialAmount: 10000,
            mode: DebtRecordMode.unlinkedWallet,
            walletUuid: null,
          ),
        ]);

        final balances = await currentBalances();
        final a = byUuid(balances, 'a');
        final b = byUuid(balances, 'b');

        // a: 100rb awal + 50rb income − 30rb transfer keluar − 10rb piutang
        //    (mode unlinked → tidak ikut; jadi hanya −30rb transfer).
        expect(a.income, 50000);
        expect(a.transferOut, 30000);
        expect(a.balance, 100000 + 50000 - 30000);
        // b: 200rb awal − 20rb expense + 30rb transfer masuk + 70rb utang.
        expect(b.expense, 20000);
        expect(b.transferIn, 30000);
        expect(b.debtIn, 70000);
        expect(b.balance, 200000 - 20000 + 30000 + 70000);
      },
    );

    test('transfer tidak terpengaruh penambahan skema utang/piutang', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 100000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 0),
      ]);
      await putTransfers([
        _transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 40000),
      ]);

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 60000);
      expect(byUuid(balances, 'b').balance, 40000);
      expect(calculateTotalWalletBalance(balances), 100000);
    });
  });

  group('data lama tetap aman setelah skema utang/piutang', () {
    test('DB era M0 terbaca utuh dengan 4 koleksi', () async {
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

      // 2. Upgrade ke skema M3 lalu migrasi data.
      testIsar = await testIsar.reopen(schemas: _schemas);
      final migrated = await WalletMigration.run(testIsar.isar);
      expect(migrated, 2);

      // 3. Tambah catatan tanpa dompet di skema baru.
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 100000,
          mode: DebtRecordMode.unlinkedWallet,
          walletUuid: null,
        ),
      ]);

      final balances = await currentBalances();
      final migratedWallet = balances.firstWhere(
        (b) => b.wallet.name == WalletMigration.defaultWalletName,
      );

      expect(migratedWallet.wallet.initialBalance, 0);
      expect(migratedWallet.income, 500000, reason: 'data lama utuh');
      expect(migratedWallet.expense, 200000);
      expect(migratedWallet.balance, 300000, reason: 'dihitung tepat sekali');
      expect(await testIsar.isar.debtRecords.where().findAll(), hasLength(1));
      expect(
        await testIsar.isar.transactionModels.where().count(),
        2,
        reason: 'data lama tidak berubah',
      );
    });
  });
}
