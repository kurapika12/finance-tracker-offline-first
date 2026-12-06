import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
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
  DebtPaymentSchema,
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

DebtPayment _payment({
  required String uuid,
  required String recordUuid,
  required double amount,
  DebtPaymentMode mode = DebtPaymentMode.unlinkedWallet,
  String? walletUuid,
}) {
  final now = DateTime(2026, 1, 20);
  return DebtPayment()
    ..uuid = uuid
    ..debtRecordUuid = recordUuid
    ..amount = amount
    ..date = now
    ..mode = mode
    ..walletUuid = walletUuid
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

  Future<void> putPayments(List<DebtPayment> list) {
    return testIsar.isar.writeTxn(
      () => testIsar.isar.debtPayments.putAll(list),
    );
  }

  Future<List<WalletBalance>> currentBalances() async {
    final wallets = await testIsar.isar.walletModels.where().findAll();
    final transactions = await testIsar.isar.transactionModels
        .where()
        .findAll();
    final transfers = await testIsar.isar.transferModels.where().findAll();
    final debts = await testIsar.isar.debtRecords.where().findAll();
    final payments = await testIsar.isar.debtPayments.where().findAll();
    return calculateWalletBalances(
      wallets,
      transactions,
      transfers,
      debts,
      payments,
    );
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

  group('dampak pembayaran pada saldo (M4)', () {
    test('pembayaran utang terhubung mengurangi saldo dompet sumber', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'tunai', name: 'Tunai', initialBalance: 500000),
      ]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 200000,
          walletUuid: 'tunai',
        ),
      ]);
      await putPayments([
        _payment(
          uuid: 'p1',
          recordUuid: 'd1',
          amount: 50000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'tunai',
        ),
      ]);

      final balances = await currentBalances();
      final tunai = byUuid(balances, 'tunai');

      expect(tunai.debtIn, 200000, reason: 'dampak catatan tetap utuh');
      expect(tunai.debtPaymentOut, 50000);
      expect(tunai.balance, 500000 + 200000 - 50000);
      expect(tunai.income, 0, reason: 'bukan pemasukan/pengeluaran');
      expect(tunai.expense, 0);
    });

    test('pembayaran piutang terhubung menambah saldo dompet tujuan', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'bsi', name: 'BSI', initialBalance: 500000),
      ]);
      await putDebts([
        _debt(
          uuid: 'r1',
          type: DebtType.receivable,
          initialAmount: 200000,
          walletUuid: 'bsi',
        ),
      ]);
      await putPayments([
        _payment(
          uuid: 'p1',
          recordUuid: 'r1',
          amount: 80000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'bsi',
        ),
      ]);

      final balances = await currentBalances();
      final bsi = byUuid(balances, 'bsi');

      expect(bsi.debtOut, 200000, reason: 'piutang keluar tetap utuh');
      expect(bsi.debtPaymentIn, 80000);
      expect(bsi.balance, 500000 - 200000 + 80000);
    });

    test('pembayaran tanpa dompet tidak mengubah saldo', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'tunai', name: 'Tunai', initialBalance: 0),
      ]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 100000,
          walletUuid: 'tunai',
        ),
      ]);
      await putPayments([
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 40000),
      ]);

      final tunai = byUuid(await currentBalances(), 'tunai');
      expect(tunai.debtPaymentIn, 0);
      expect(tunai.debtPaymentOut, 0);
      expect(tunai.balance, 100000, reason: 'hanya dampak catatan');
    });

    test('mode pembayaran independen dari mode catatan awal', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 100000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 100000),
      ]);
      // Catatan tanpa dompet + pembayaran terhubung: hanya pembayaran yang
      // menyentuh saldo.
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 500000,
          mode: DebtRecordMode.unlinkedWallet,
          walletUuid: null,
        ),
        // Catatan terhubung + pembayaran tanpa dompet: hanya catatan yang
        // menyentuh saldo.
        _debt(
          uuid: 'd2',
          type: DebtType.debt,
          initialAmount: 200000,
          walletUuid: 'b',
        ),
      ]);
      await putPayments([
        _payment(
          uuid: 'p1',
          recordUuid: 'd1',
          amount: 50000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'a',
        ),
        _payment(
          uuid: 'p2',
          recordUuid: 'd2',
          amount: 60000,
          mode: DebtPaymentMode.unlinkedWallet,
        ),
      ]);

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 100000 - 50000);
      expect(byUuid(balances, 'a').debtIn, 0, reason: 'catatan tanpa dompet');
      expect(byUuid(balances, 'b').balance, 100000 + 200000);
      expect(
        byUuid(balances, 'b').debtPaymentOut,
        0,
        reason: 'pembayaran tanpa dompet',
      );
    });

    test('edit pembayaran menyesuaikan dampak saldo secara atomik', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([_wallet(uuid: 'a', name: 'A')]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          initialAmount: 100000,
          walletUuid: 'a',
        ),
      ]);
      await putPayments([
        _payment(
          uuid: 'p1',
          recordUuid: 'd1',
          amount: 40000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'a',
        ),
      ]);
      expect(byUuid(await currentBalances(), 'a').balance, 60000);

      // Naikkan nominal: dampak keluar membesar.
      final stored =
          (await testIsar.isar.debtPayments
                .filter()
                .uuidEqualTo('p1')
                .findFirst())!
            ..amount = 70000;
      await testIsar.isar.writeTxn(
        () => testIsar.isar.debtPayments.put(stored),
      );
      expect(byUuid(await currentBalances(), 'a').balance, 30000);

      // Pindah ke tanpa dompet: dampak pembayaran hilang total.
      stored
        ..mode = DebtPaymentMode.unlinkedWallet
        ..walletUuid = null;
      await testIsar.isar.writeTxn(
        () => testIsar.isar.debtPayments.put(stored),
      );
      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, 100000);
      expect(byUuid(balances, 'a').debtPaymentOut, 0);
    });

    test('hapus pembayaran membalikkan dampak saldo', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([_wallet(uuid: 'a', name: 'A')]);
      await putDebts([
        _debt(
          uuid: 'd1',
          type: DebtType.receivable,
          initialAmount: 100000,
          walletUuid: 'a',
        ),
      ]);
      await putPayments([
        _payment(
          uuid: 'p1',
          recordUuid: 'd1',
          amount: 30000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'a',
        ),
      ]);
      // Piutang: saldo = 0 − 100rb + 30rb = −70rb.
      expect(byUuid(await currentBalances(), 'a').balance, -70000);

      final target = (await testIsar.isar.debtPayments
          .filter()
          .uuidEqualTo('p1')
          .findFirst())!;
      await testIsar.isar.writeTxn(
        () => testIsar.isar.debtPayments.delete(target.isarId),
      );

      final balances = await currentBalances();
      expect(byUuid(balances, 'a').balance, -100000);
      expect(byUuid(balances, 'a').debtPaymentIn, 0);
      expect(
        await testIsar.isar.debtRecords.where().count(),
        1,
        reason: 'catatan tetap ada',
      );
    });

    test('regresi M1–M3 + pembayaran saling tidak mengganggu', () async {
      testIsar = await openTestIsar(schemas: _schemas);
      await putWallets([
        _wallet(uuid: 'a', name: 'A', initialBalance: 100000),
        _wallet(uuid: 'b', name: 'B', initialBalance: 0),
      ]);
      await putTransactions([
        _tx(
          uuid: 'tx1',
          type: TransactionType.income,
          amount: 50000,
          walletUuid: 'a',
          category: 'Gaji',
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
          walletUuid: 'a',
        ),
      ]);
      await putPayments([
        _payment(
          uuid: 'pd',
          recordUuid: 'd1',
          amount: 20000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'b',
        ),
        _payment(
          uuid: 'pr',
          recordUuid: 'r1',
          amount: 5000,
          mode: DebtPaymentMode.linkedWallet,
          walletUuid: 'a',
        ),
      ]);

      final balances = await currentBalances();
      final a = byUuid(balances, 'a');
      final b = byUuid(balances, 'b');

      // a: 100rb + 50rb income − 30rb transfer − 10rb piutang + 5rb
      //    pembayaran piutang masuk.
      expect(a.income, 50000);
      expect(a.transferOut, 30000);
      expect(a.balance, 100000 + 50000 - 30000 - 10000 + 5000);
      // b: 0 + 30rb transfer + 70rb utang − 20rb pembayaran utang keluar.
      expect(b.debtIn, 70000);
      expect(b.debtPaymentOut, 20000);
      expect(b.balance, 0 + 30000 + 70000 - 20000);
      expect(calculateTotalWalletBalance(balances), 115000 + 80000);
    });
  });

  group('data lama tetap aman setelah skema utang/piutang', () {
    test('DB era M0 terbaca utuh dengan 5 koleksi', () async {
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
