import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/data/repositories/wallet_repository_impl.dart';
import 'package:finance_tracker/features/wallet/data/services/wallet_migration.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_balance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';

import 'isar_test_helper.dart';
import 'legacy_transaction_model.dart';

List<CollectionSchema<dynamic>> get _newSchemas => const [
  TransactionModelSchema,
  WalletModelSchema,
];

TransactionModel _newTransaction({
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

LegacyTransactionModel _legacyTransaction({
  required String uuid,
  required TransactionType type,
  required double amount,
  String category = 'Makanan',
  String? note,
}) {
  final now = DateTime(2026, 1, 1);
  return LegacyTransactionModel()
    ..uuid = uuid
    ..type = type
    ..amount = amount
    ..category = category
    ..note = note
    ..date = now
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  late TestIsar testIsar;

  setUpAll(() async {
    await initIsarForTest();
  });

  tearDown(() async {
    try {
      await testIsar.close();
    } catch (_) {
      // Gagal membuka DB berarti test sudah gagal; jangan sembunyikan error.
    }
  });

  group('upgrade skema (data lama tetap terbaca)', () {
    test('transaksi lama terbaca utuh dengan walletUuid null', () async {
      testIsar = await openTestIsar(
        schemas: const [LegacyTransactionModelSchema],
      );
      final legacy = _legacyTransaction(
        uuid: 'old-1',
        type: TransactionType.income,
        amount: 75000,
        category: 'Gaji',
        note: 'transaksi era sebelum dompet',
      );
      await testIsar.isar.writeTxn(
        () => testIsar.isar.legacyTransactionModels.put(legacy),
      );

      testIsar = await testIsar.reopen(schemas: _newSchemas);
      final migrated = await testIsar.isar.transactionModels.get(legacy.isarId);

      expect(migrated, isNotNull);
      expect(migrated!.uuid, 'old-1');
      expect(migrated.type, TransactionType.income);
      expect(migrated.amount, 75000);
      expect(migrated.category, 'Gaji');
      expect(migrated.note, 'transaksi era sebelum dompet');
      expect(migrated.walletUuid, isNull, reason: 'data lama belum terhubung');
      expect(migrated.createdAt.year, 2026);
    });

    test(
      'walletUuid baru dan koleksi WalletModel tersedia di DB lama',
      () async {
        testIsar = await openTestIsar(
          schemas: const [LegacyTransactionModelSchema],
        );
        await testIsar.isar.writeTxn(
          () => testIsar.isar.legacyTransactionModels.putAll([
            _legacyTransaction(
              uuid: 'old-1',
              type: TransactionType.income,
              amount: 1000,
            ),
            _legacyTransaction(
              uuid: 'old-2',
              type: TransactionType.expense,
              amount: 400,
            ),
          ]),
        );

        testIsar = await testIsar.reopen(schemas: _newSchemas);

        expect(await testIsar.isar.transactionModels.count(), 2);
        expect(await testIsar.isar.walletModels.count(), 0);
      },
    );
  });

  group('migrasi data lama', () {
    test(
      'membuat dompet default dan menghubungkan seluruh transaksi lama',
      () async {
        testIsar = await openTestIsar(
          schemas: const [LegacyTransactionModelSchema],
        );
        await testIsar.isar.writeTxn(
          () => testIsar.isar.legacyTransactionModels.putAll([
            _legacyTransaction(
              uuid: 'old-in',
              type: TransactionType.income,
              amount: 500000,
              category: 'Gaji',
            ),
            _legacyTransaction(
              uuid: 'old-out-1',
              type: TransactionType.expense,
              amount: 120000,
            ),
            _legacyTransaction(
              uuid: 'old-out-2',
              type: TransactionType.expense,
              amount: 80000,
            ),
          ]),
        );
        testIsar = await testIsar.reopen(schemas: _newSchemas);

        final migrated = await WalletMigration.run(testIsar.isar);

        expect(migrated, 3, reason: 'semua transaksi lama terhubung');

        final wallets = await testIsar.isar.walletModels.where().findAll();
        expect(wallets, hasLength(1));
        expect(wallets.first.name, WalletMigration.defaultWalletName);
        expect(
          wallets.first.initialBalance,
          0,
          reason: 'saldo awal 0 agar tidak dihitung ganda',
        );
        expect(wallets.first.isDefault, isTrue);

        final transactions = await testIsar.isar.transactionModels
            .where()
            .findAll();
        expect(transactions, everyElement((t) => t.walletUuid != null));
        expect(transactions.map((t) => t.walletUuid).toSet(), {
          wallets.first.uuid,
        });
      },
    );

    test('saldo dompet hasil migrasi = pemasukan - pengeluaran', () async {
      testIsar = await openTestIsar(
        schemas: const [LegacyTransactionModelSchema],
      );
      await testIsar.isar.writeTxn(
        () => testIsar.isar.legacyTransactionModels.putAll([
          _legacyTransaction(
            uuid: 'old-in',
            type: TransactionType.income,
            amount: 500000,
            category: 'Gaji',
          ),
          _legacyTransaction(
            uuid: 'old-out',
            type: TransactionType.expense,
            amount: 200000,
          ),
        ]),
      );
      testIsar = await testIsar.reopen(schemas: _newSchemas);
      await WalletMigration.run(testIsar.isar);

      final wallet = (await testIsar.isar.walletModels.where().findFirst())!;
      final transactions = await testIsar.isar.transactionModels
          .where()
          .findAll();
      final balance = calculateWalletBalance(wallet, transactions);

      expect(balance.income, 500000);
      expect(balance.expense, 200000);
      expect(balance.balance, 300000, reason: 'tidak ada penghitungan ganda');
      expect(balance.balance, isNot(500000 + 300000));
    });

    test('idempotent: dijalankan dua kali tidak mengubah hasil', () async {
      testIsar = await openTestIsar(
        schemas: const [LegacyTransactionModelSchema],
      );
      await testIsar.isar.writeTxn(
        () => testIsar.isar.legacyTransactionModels.putAll([
          _legacyTransaction(
            uuid: 'old-1',
            type: TransactionType.income,
            amount: 10000,
          ),
          _legacyTransaction(
            uuid: 'old-2',
            type: TransactionType.expense,
            amount: 3000,
          ),
        ]),
      );
      testIsar = await testIsar.reopen(schemas: _newSchemas);

      final first = await WalletMigration.run(testIsar.isar);
      final second = await WalletMigration.run(testIsar.isar);

      expect(first, 2);
      expect(second, 0, reason: 'tidak ada sisa transaksi tanpa dompet');
      expect(await testIsar.isar.walletModels.count(), 1);
      expect(await testIsar.isar.transactionModels.count(), 2);
    });

    test('tanpa transaksi lama, tidak membuat dompet apa pun', () async {
      testIsar = await openTestIsar(schemas: _newSchemas);

      final migrated = await WalletMigration.run(testIsar.isar);

      expect(migrated, 0);
      expect(await testIsar.isar.walletModels.count(), 0);
    });

    test(
      'memakai dompet default yang sudah ada, saldo awal tidak disentuh',
      () async {
        testIsar = await openTestIsar(schemas: _newSchemas);
        final repo = WalletRepositoryImpl(testIsar.isar);
        await repo.addWallet(
          WalletModel()
            ..uuid = 'existing-wallet'
            ..name = 'Dompet Saya'
            ..type = WalletType.bank
            ..initialBalance = 200000
            ..isDefault = true
            ..createdAt = DateTime(2026, 1, 1)
            ..updatedAt = DateTime(2026, 1, 1),
        );
        // Transaksi lama yang belum punya dompet.
        final orphans = [
          _newTransaction(
            uuid: 'old-in',
            type: TransactionType.income,
            amount: 50000,
            walletUuid: null,
          ),
        ];
        await testIsar.isar.writeTxn(
          () => testIsar.isar.transactionModels.putAll(orphans),
        );

        final migrated = await WalletMigration.run(testIsar.isar);

        expect(migrated, 1);
        final wallets = await testIsar.isar.walletModels.where().findAll();
        expect(wallets, hasLength(1), reason: 'tidak membuat dompet baru');
        expect(wallets.first.uuid, 'existing-wallet');
        expect(
          wallets.first.initialBalance,
          200000,
          reason: 'saldo awal dompet lama tidak diubah',
        );

        final transactions = await testIsar.isar.transactionModels
            .where()
            .findAll();
        expect(transactions.single.walletUuid, 'existing-wallet');

        final balance = calculateWalletBalance(wallets.first, transactions);
        expect(balance.balance, 250000, reason: 'saldo awal + pemasukan lama');
      },
    );

    test(
      'memprioritaskan dompet default aktif saat menautkan transaksi',
      () async {
        testIsar = await openTestIsar(schemas: _newSchemas);
        final repo = WalletRepositoryImpl(testIsar.isar);
        await repo.addWallet(
          WalletModel()
            ..uuid = 'w-non-default'
            ..name = 'Tanpa Default'
            ..type = WalletType.cash
            ..initialBalance = 0
            ..isDefault = false
            ..createdAt = DateTime(2026, 1, 1)
            ..updatedAt = DateTime(2026, 1, 1),
        );
        await repo.addWallet(
          WalletModel()
            ..uuid = 'w-default'
            ..name = 'Default'
            ..type = WalletType.bank
            ..initialBalance = 0
            ..isDefault = true
            ..createdAt = DateTime(2026, 1, 1)
            ..updatedAt = DateTime(2026, 1, 1),
        );

        final orphans = [
          _newTransaction(
            uuid: 't-orphan',
            type: TransactionType.income,
            amount: 1000,
            walletUuid: null,
          ),
        ];
        await testIsar.isar.writeTxn(
          () => testIsar.isar.transactionModels.putAll(orphans),
        );

        final migrated = await WalletMigration.run(testIsar.isar);

        expect(migrated, 1);
        final transaction = await testIsar.isar.transactionModels.get(
          orphans.single.isarId,
        );
        expect(transaction!.walletUuid, 'w-default');
      },
    );
  });
}
