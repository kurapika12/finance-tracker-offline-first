import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/data/repositories/wallet_repository_impl.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_balance.dart';
import 'package:flutter_test/flutter_test.dart';

import 'isar_test_helper.dart';

WalletModel _newWallet({
  required String uuid,
  required String name,
  double initialBalance = 0,
  bool isDefault = false,
  WalletType type = WalletType.cash,
  bool isArchived = false,
}) {
  final now = DateTime.now();
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = type
    ..initialBalance = initialBalance
    ..isDefault = isDefault
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

TransactionModel _newTransaction({
  required String uuid,
  required TransactionType type,
  required double amount,
  required String walletUuid,
}) {
  final now = DateTime.now();
  return TransactionModel()
    ..uuid = uuid
    ..type = type
    ..amount = amount
    ..category = 'Makanan'
    ..walletUuid = walletUuid
    ..date = now
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  late TestIsar testIsar;
  late WalletRepositoryImpl repo;

  setUpAll(() async {
    await initIsarForTest();
  });

  setUp(() async {
    testIsar = await openTestIsar(
      schemas: const [TransactionModelSchema, WalletModelSchema],
    );
    repo = WalletRepositoryImpl(testIsar.isar);
  });

  tearDown(() async {
    await testIsar.close();
  });

  group('pembuatan dompet', () {
    test('dompet pertama otomatis menjadi default', () async {
      await repo.addWallet(
        _newWallet(uuid: 'w1', name: 'Tunai', initialBalance: 50000),
      );

      final wallets = await repo.getWallets(includeArchived: true);
      expect(wallets, hasLength(1));
      expect(wallets.first.name, 'Tunai');
      expect(wallets.first.isDefault, isTrue);
      expect(wallets.first.isArchived, isFalse);
    });

    test('dompet kedua tidak otomatis default', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));
      await repo.addWallet(_newWallet(uuid: 'w2', name: 'Bank'));

      final defaultWallet = await repo.getDefaultWallet();
      expect(defaultWallet?.uuid, 'w1');

      final wallets = await repo.getWallets(includeArchived: true);
      expect(wallets.where((w) => w.isDefault), hasLength(1));
    });

    test('data dompet bertahan setelah dibaca ulang', () async {
      await repo.addWallet(
        _newWallet(
          uuid: 'w1',
          name: 'E-Wallet Harian',
          initialBalance: 123456,
          type: WalletType.eWallet,
        ),
      );

      final loaded = await repo.getByUuid('w1');
      expect(loaded, isNotNull);
      expect(loaded!.name, 'E-Wallet Harian');
      expect(loaded.initialBalance, 123456);
      expect(loaded.type, WalletType.eWallet);
      expect(loaded.createdAt, isNotNull);
      expect(loaded.updatedAt, isNotNull);
    });
  });

  group('saldo awal', () {
    test('saldo awal 0 diperbolehkan dan tersimpan', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));

      final loaded = await repo.getByUuid('w1');
      expect(loaded!.initialBalance, 0);
    });

    test('saldo awal bukan bagian dari pemasukan', () async {
      await repo.addWallet(
        _newWallet(uuid: 'w1', name: 'Tabungan', initialBalance: 500000),
      );
      final wallet = (await repo.getByUuid('w1'))!;

      final balance = calculateWalletBalance(wallet, const []);

      expect(balance.income, 0, reason: 'saldo awal tidak boleh jadi income');
      expect(balance.balance, 500000);
    });

    test('saldo awal + transaksi terhitung tepat sekali', () async {
      await repo.addWallet(
        _newWallet(uuid: 'w1', name: 'Tunai', initialBalance: 100000),
      );
      final wallet = (await repo.getByUuid('w1'))!;
      final transactions = [
        _newTransaction(
          uuid: 't1',
          type: TransactionType.income,
          amount: 40000,
          walletUuid: 'w1',
        ),
        _newTransaction(
          uuid: 't2',
          type: TransactionType.expense,
          amount: 25000,
          walletUuid: 'w1',
        ),
      ];

      final balance = calculateWalletBalance(wallet, transactions);

      expect(balance.balance, 115000);
      expect(balance.balance, isNot(100000 + 40000 - 25000 + 100000));
    });
  });

  group('edit & default', () {
    test('update dompet menyimpan perubahan dan waktu', () async {
      await repo.addWallet(
        _newWallet(uuid: 'w1', name: 'Tunai', initialBalance: 1000),
      );
      final wallet = (await repo.getByUuid('w1'))!;
      final before = wallet.updatedAt;

      await Future<void>.delayed(const Duration(milliseconds: 5));
      wallet
        ..name = 'Tunai Baru'
        ..initialBalance = 9999;
      await repo.updateWallet(wallet);

      final loaded = await repo.getByUuid('w1');
      expect(loaded!.name, 'Tunai Baru');
      expect(loaded.initialBalance, 9999);
      expect(loaded.updatedAt.isAfter(before), isTrue);
    });

    test('setDefaultWallet memindahkan status default', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));
      await repo.addWallet(_newWallet(uuid: 'w2', name: 'Bank'));

      await repo.setDefaultWallet('w2');

      expect((await repo.getByUuid('w1'))!.isDefault, isFalse);
      expect((await repo.getByUuid('w2'))!.isDefault, isTrue);
      expect((await repo.getDefaultWallet())!.uuid, 'w2');
    });
  });

  group('arsip', () {
    test('dompet aktif tidak muncul di daftar tanpa arsip', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));
      await repo.addWallet(_newWallet(uuid: 'w2', name: 'Bank'));

      await repo.archiveWallet('w2');

      final active = await repo.getWallets();
      final all = await repo.getWallets(includeArchived: true);
      expect(active.map((w) => w.uuid), ['w1']);
      expect(all.map((w) => w.uuid), ['w1', 'w2']);
    });

    test('arsip dompet terakhir ditolak', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));

      await expectLater(repo.archiveWallet('w1'), throwsA(isA<StateError>()));
      expect((await repo.getByUuid('w1'))!.isArchived, isFalse);
    });

    test('mengarsipkan dompet default memindahkan default', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));
      await repo.addWallet(_newWallet(uuid: 'w2', name: 'Bank'));

      await repo.archiveWallet('w1');

      expect((await repo.getByUuid('w1'))!.isArchived, isTrue);
      expect((await repo.getByUuid('w1'))!.isDefault, isFalse);
      expect((await repo.getByUuid('w2'))!.isDefault, isTrue);
    });

    test('unarchive mengaktifkan kembali dompet', () async {
      await repo.addWallet(_newWallet(uuid: 'w1', name: 'Tunai'));
      await repo.addWallet(_newWallet(uuid: 'w2', name: 'Bank'));
      await repo.archiveWallet('w2');

      await repo.unarchiveWallet('w2');

      final loaded = await repo.getByUuid('w2');
      expect(loaded!.isArchived, isFalse);
      expect((await repo.getWallets()).map((w) => w.uuid), ['w1', 'w2']);
    });
  });
}
