import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_record_repository_impl.dart';
import 'package:finance_tracker/features/debt/domain/debt_status.dart';
import 'package:finance_tracker/features/debt/domain/debt_validation.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';

import 'isar_test_helper.dart';

// DebtPaymentSchema ikut dibuka: updateDebt memeriksa riwayat pembayaran
// di dalam writeTxn (guard M4).
List<CollectionSchema<dynamic>> get _schemas => const [
  DebtRecordSchema,
  DebtPaymentSchema,
];

DebtRecord _record({
  required String uuid,
  required DebtType type,
  String personName = 'Budi',
  double initialAmount = 100000,
  DebtRecordMode mode = DebtRecordMode.unlinkedWallet,
  String? walletUuid,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 10);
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

WalletModel _wallet(String uuid, String name, {bool isArchived = false}) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.cash
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  TestIsar? testIsar;
  late DebtRecordRepositoryImpl repo;

  setUpAll(() async {
    await initIsarForTest();
  });

  tearDown(() async {
    final opened = testIsar;
    testIsar = null;
    // Test murni (tanpa Isar) tidak membuka instance — aman diabaikan.
    try {
      await opened?.close();
    } catch (_) {
      // Sudah tertutup oleh test sebelumnya.
    }
  });

  Future<void> openRepo() async {
    testIsar = await openTestIsar(schemas: _schemas);
    repo = DebtRecordRepositoryImpl(testIsar!.isar);
  }

  group('pembuatan catatan', () {
    test('catatan debt tersimpan dan terbaca', () async {
      await openRepo();
      await repo.addDebt(
        _record(
          uuid: 'd1',
          type: DebtType.debt,
          personName: 'Andi',
          initialAmount: 250000,
        ),
      );

      final all = await repo.getAllDebts();
      expect(all, hasLength(1));
      expect(all.first.uuid, 'd1');
      expect(all.first.type, DebtType.debt);
      expect(all.first.personName, 'Andi');
      expect(all.first.initialAmount, 250000);
      expect(all.first.isArchived, isFalse);
      expect(await repo.getByUuid('d1'), isNotNull);
    });

    test('catatan receivable tersimpan dan terbaca', () async {
      await openRepo();
      await repo.addDebt(
        _record(
          uuid: 'r1',
          type: DebtType.receivable,
          personName: 'Sari',
          initialAmount: 75000,
          mode: DebtRecordMode.linkedWallet,
          walletUuid: 'dompet-a',
        ),
      );

      final all = await repo.getAllDebts();
      expect(all, hasLength(1));
      expect(all.first.type, DebtType.receivable);
      expect(all.first.mode, DebtRecordMode.linkedWallet);
      expect(all.first.walletUuid, 'dompet-a');
    });

    test('uuid ganda ditolak index unik Isar', () async {
      await openRepo();
      await repo.addDebt(_record(uuid: 'dup', type: DebtType.debt));
      await expectLater(
        repo.addDebt(_record(uuid: 'dup', type: DebtType.receivable)),
        throwsA(isA<IsarError>()),
      );
    });

    test('edit memperbarui data dan updatedAt', () async {
      await openRepo();
      await repo.addDebt(
        _record(uuid: 'd1', type: DebtType.debt, personName: 'Andi'),
      );
      final before = (await repo.getByUuid('d1'))!;
      final beforeUpdatedAt = before.updatedAt;

      final updated = before
        ..personName = 'Andi (diperbarui)'
        ..initialAmount = 999;
      await repo.updateDebt(updated);

      final after = (await repo.getByUuid('d1'))!;
      expect(after.personName, 'Andi (diperbarui)');
      expect(after.initialAmount, 999);
      expect(
        after.updatedAt.isAfter(beforeUpdatedAt),
        isTrue,
        reason: 'updatedAt harus maju',
      );
    });
  });

  group('validasi nama dan nominal', () {
    test('nama kosong ditolak', () {
      final result = validateDebtRecord(
        availableWallets: const [],
        mode: DebtRecordMode.unlinkedWallet,
        personName: '   ',
        amount: 10000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, 'Nama orang wajib diisi');
    });

    test('nama null ditolak', () {
      final result = validateDebtRecord(
        availableWallets: const [],
        mode: DebtRecordMode.unlinkedWallet,
        personName: null,
        amount: 10000,
      );
      expect(result.isValid, isFalse);
    });

    test('nominal 0, negatif, dan null ditolak', () {
      for (final amount in <double?>[0, -5, null]) {
        final result = validateDebtRecord(
          availableWallets: const [],
          mode: DebtRecordMode.unlinkedWallet,
          personName: 'Budi',
          amount: amount,
        );
        expect(result.isValid, isFalse, reason: 'amount=$amount');
        expect(result.error, 'Nominal harus lebih besar dari nol');
      }
    });

    test('mode tanpa dompet valid tanpa pemilihan dompet', () {
      final result = validateDebtRecord(
        availableWallets: const [],
        mode: DebtRecordMode.unlinkedWallet,
        personName: 'Budi',
        amount: 5000,
        walletUuid: null,
      );
      expect(result.isValid, isTrue);
      expect(result.wallet, isNull);
    });

    test('mode terhubung wajib memilih dompet', () {
      final result = validateDebtRecord(
        availableWallets: [_wallet('a', 'Tunai')],
        mode: DebtRecordMode.linkedWallet,
        personName: 'Budi',
        amount: 5000,
        walletUuid: null,
      );
      expect(result.isValid, isFalse);
      expect(result.error, 'Pilih dompet');
    });
  });

  group('dompet yang boleh dipakai', () {
    test('hanya dompet aktif yang diterima validasi', () {
      final active = _wallet('aktif', 'Aktif');
      final archived = _wallet('arsip', 'Arsip', isArchived: true);

      final ok = validateDebtRecord(
        availableWallets: [active],
        mode: DebtRecordMode.linkedWallet,
        personName: 'Budi',
        amount: 1000,
        walletUuid: 'aktif',
      );
      expect(ok.isValid, isTrue);

      // Dompet arsip tidak disertakan daftar aktif → ditolak.
      final rejected = validateDebtRecord(
        availableWallets: [active],
        mode: DebtRecordMode.linkedWallet,
        personName: 'Budi',
        amount: 1000,
        walletUuid: 'arsip',
      );
      expect(rejected.isValid, isFalse);
      expect(rejected.error, 'Dompet tidak ditemukan atau sudah diarsipkan');

      // Saat edit, dompet arsip milik catatan ikut disertakan → diterima.
      final kept = validateDebtRecord(
        availableWallets: [active, archived],
        mode: DebtRecordMode.linkedWallet,
        personName: 'Budi',
        amount: 1000,
        walletUuid: 'arsip',
      );
      expect(kept.isValid, isTrue);
      expect(kept.wallet!.uuid, 'arsip');
    });
  });

  group('arsip menjaga histori', () {
    test('arsip menyembunyikan dari aktif tapi data tetap ada', () async {
      await openRepo();
      await repo.addDebt(
        _record(uuid: 'd1', type: DebtType.debt, personName: 'Andi'),
      );

      await repo.setArchived('d1', archived: true);

      final all = await repo.getAllDebts();
      expect(all, hasLength(1), reason: 'tidak ada penghapusan fisik');
      expect(all.first.isArchived, isTrue);
      expect(all.first.personName, 'Andi', reason: 'histori utuh');

      await repo.setArchived('d1', archived: false);
      final restored = await repo.getByUuid('d1');
      expect(restored!.isArchived, isFalse);
    });

    test('arsip pada catatan tak dikenal aman', () async {
      await openRepo();
      await repo.setArchived('tidak-ada', archived: true);
      expect(await repo.getAllDebts(), isEmpty);
    });
  });

  group('status (fondasi pembayaran M4)', () {
    test('tanpa pembayaran → Belum Dibayar', () {
      expect(computeDebtStatus(initialAmount: 100000), DebtStatus.belumDibayar);
      expect(
        computeDebtStatus(initialAmount: 100000, paidAmount: 0),
        DebtStatus.belumDibayar,
      );
    });

    test('sebagian → Sebagian, lunas → Lunas', () {
      expect(
        computeDebtStatus(initialAmount: 100000, paidAmount: 40000),
        DebtStatus.sebagian,
      );
      expect(
        computeDebtStatus(initialAmount: 100000, paidAmount: 100000),
        DebtStatus.lunas,
      );
      expect(
        computeDebtStatus(initialAmount: 100000, paidAmount: 150000),
        DebtStatus.lunas,
        reason: 'bayar lebih dari nominal tetap lunas',
      );
    });

    test('sisa nominal tidak pernah negatif', () {
      expect(debtRemainingAmount(initialAmount: 100000), 100000);
      expect(
        debtRemainingAmount(initialAmount: 100000, paidAmount: 30000),
        70000,
      );
      expect(debtRemainingAmount(initialAmount: 100000, paidAmount: 120000), 0);
    });

    test('edit hanya bila belum ada pembayaran', () {
      expect(canEditDebt(paidAmount: 0), isTrue);
      expect(canEditDebt(paidAmount: 1), isFalse);
    });

    test('ringkasan menghitung aktif dan mengecualikan arsip', () {
      final records = [
        _record(uuid: 'd1', type: DebtType.debt, initialAmount: 100000),
        _record(uuid: 'd2', type: DebtType.debt, initialAmount: 50000),
        _record(uuid: 'r1', type: DebtType.receivable, initialAmount: 80000),
        _record(
          uuid: 'd3',
          type: DebtType.debt,
          initialAmount: 999999,
          isArchived: true,
        ),
      ];

      final summary = summarizeDebts(records);
      expect(summary.activeDebtCount, 2);
      expect(summary.activeReceivableCount, 1);
      expect(summary.activeCount, 3);
      expect(summary.totalDebtRemaining, 150000);
      expect(summary.totalReceivableRemaining, 80000);
    });
  });

  group('parse nominal', () {
    test('format ribuan dibersihkan', () {
      expect(parseDebtAmount('1.000.000'), 1000000);
      expect(parseDebtAmount('50000'), 50000);
      expect(parseDebtAmount(''), isNull);
      expect(parseDebtAmount('abc'), isNull);
      expect(parseDebtAmount('0'), isNull);
      expect(parseDebtAmount('-10'), isNull);
    });
  });
}
