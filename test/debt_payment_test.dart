import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_payment_repository_impl.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_record_repository_impl.dart';
import 'package:finance_tracker/features/debt/domain/debt_payment_validation.dart';
import 'package:finance_tracker/features/debt/domain/debt_status.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';

import 'isar_test_helper.dart';

List<CollectionSchema<dynamic>> get _schemas => const [
  DebtRecordSchema,
  DebtPaymentSchema,
  WalletModelSchema,
];

DebtRecord _record({
  required String uuid,
  required DebtType type,
  double initialAmount = 100000,
  DebtRecordMode mode = DebtRecordMode.unlinkedWallet,
  String? walletUuid,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 10);
  return DebtRecord()
    ..uuid = uuid
    ..type = type
    ..personName = 'Budi'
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
  DateTime? date,
}) {
  final now = date ?? DateTime(2026, 1, 20);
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
  late DebtPaymentRepositoryImpl paymentRepo;
  late DebtRecordRepositoryImpl recordRepo;

  setUpAll(() async {
    await initIsarForTest();
  });

  tearDown(() async {
    final opened = testIsar;
    testIsar = null;
    try {
      await opened?.close();
    } catch (_) {
      // Sudah tertutup oleh test sebelumnya.
    }
  });

  Future<void> openRepo({List<DebtRecord> records = const []}) async {
    testIsar = await openTestIsar(schemas: _schemas);
    paymentRepo = DebtPaymentRepositoryImpl(testIsar!.isar);
    recordRepo = DebtRecordRepositoryImpl(testIsar!.isar);
    if (records.isNotEmpty) {
      await testIsar!.isar.writeTxn(
        () => testIsar!.isar.debtRecords.putAll(records),
      );
    }
  }

  Future<void> putWallets(List<WalletModel> wallets) {
    return testIsar!.isar.writeTxn(
      () => testIsar!.isar.walletModels.putAll(wallets),
    );
  }

  group('validasi pembayaran', () {
    test('nominal 0, negatif, dan null ditolak', () {
      for (final amount in <double?>[0, -5, null]) {
        final result = validateDebtPayment(
          availableWallets: const [],
          mode: DebtPaymentMode.unlinkedWallet,
          initialAmount: 100000,
          otherPaymentsTotal: 0,
          recordArchived: false,
          amount: amount,
        );
        expect(result.isValid, isFalse, reason: 'amount=$amount');
        expect(
          result.error,
          amount == null
              ? 'Nominal pembayaran wajib diisi'
              : 'Nominal pembayaran harus lebih besar dari nol',
        );
      }
    });

    test('pembayaran melebihi sisa nominal ditolak', () {
      final result = validateDebtPayment(
        availableWallets: const [],
        mode: DebtPaymentMode.unlinkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 60000,
        recordArchived: false,
        amount: 50000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, 'Pembayaran melebihi sisa nominal catatan');
    });

    test('pembayaran tepat sisa nominal diperbolehkan', () {
      final result = validateDebtPayment(
        availableWallets: const [],
        mode: DebtPaymentMode.unlinkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 60000,
        recordArchived: false,
        amount: 40000,
      );
      expect(result.isValid, isTrue);
    });

    test('catatan lunas ditolak', () {
      final result = validateDebtPayment(
        availableWallets: const [],
        mode: DebtPaymentMode.unlinkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 100000,
        recordArchived: false,
        amount: 1,
      );
      expect(result.isValid, isFalse);
      expect(result.error, 'Catatan sudah lunas');
    });

    test('catatan terarsip ditolak', () {
      final result = validateDebtPayment(
        availableWallets: const [],
        mode: DebtPaymentMode.unlinkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 0,
        recordArchived: true,
        amount: 10000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('diarsipkan'));
    });

    test('mode tanpa dompet wajib menyimpan dompet null', () {
      final withWallet = validateDebtPayment(
        availableWallets: [_wallet('a', 'Tunai')],
        mode: DebtPaymentMode.unlinkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 0,
        recordArchived: false,
        amount: 10000,
        walletUuid: 'a',
      );
      expect(withWallet.isValid, isFalse);
      expect(
        withWallet.error,
        'Mode tanpa dompet tidak boleh menyimpan dompet',
      );

      final withoutWallet = validateDebtPayment(
        availableWallets: [_wallet('a', 'Tunai')],
        mode: DebtPaymentMode.unlinkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 0,
        recordArchived: false,
        amount: 10000,
        walletUuid: null,
      );
      expect(withoutWallet.isValid, isTrue);
    });

    test('mode terhubung wajib memilih dompet aktif', () {
      final noWallet = validateDebtPayment(
        availableWallets: [_wallet('a', 'Tunai')],
        mode: DebtPaymentMode.linkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 0,
        recordArchived: false,
        amount: 10000,
        walletUuid: null,
      );
      expect(noWallet.isValid, isFalse);
      expect(noWallet.error, 'Pilih dompet untuk pembayaran terhubung');

      final unknown = validateDebtPayment(
        availableWallets: [_wallet('a', 'Tunai')],
        mode: DebtPaymentMode.linkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 0,
        recordArchived: false,
        amount: 10000,
        walletUuid: 'tidak-ada',
      );
      expect(unknown.isValid, isFalse);
      expect(unknown.error, 'Dompet tidak ditemukan atau sudah diarsipkan');

      final ok = validateDebtPayment(
        availableWallets: [_wallet('a', 'Tunai')],
        mode: DebtPaymentMode.linkedWallet,
        initialAmount: 100000,
        otherPaymentsTotal: 0,
        recordArchived: false,
        amount: 10000,
        walletUuid: 'a',
      );
      expect(ok.isValid, isTrue);
      expect(ok.wallet!.uuid, 'a');
    });

    test('label dompet pembayaran berbeda dari label catatan', () {
      expect(paymentWalletLabelFor(DebtType.debt), 'Dompet sumber');
      expect(
        paymentWalletLabelFor(DebtType.receivable),
        'Dompet tujuan penerimaan',
      );
    });
  });

  group('repository pembayaran', () {
    test('pembayaran tersimpan dan terkait ke catatan yang benar', () async {
      await openRepo(
        records: [
          _record(uuid: 'd1', type: DebtType.debt),
          _record(uuid: 'r1', type: DebtType.receivable),
        ],
      );

      await paymentRepo.addPayment(
        _payment(
          uuid: 'p1',
          recordUuid: 'd1',
          amount: 30000,
          date: DateTime(2026, 1, 20),
        ),
      );
      await paymentRepo.addPayment(
        _payment(
          uuid: 'p2',
          recordUuid: 'd1',
          amount: 20000,
          date: DateTime(2026, 1, 22),
        ),
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p3', recordUuid: 'r1', amount: 10000),
      );

      final forD1 = await paymentRepo.getPaymentsForRecord('d1');
      expect(forD1, hasLength(2), reason: 'relasi per catatan');
      expect(
        forD1.first.uuid,
        'p2',
        reason: 'urut tanggal pembayaran terbaru dahulu',
      );
      expect(await paymentRepo.getPaymentsForRecord('r1'), hasLength(1));
      expect(await paymentRepo.getAllPayments(), hasLength(3));
      expect((await paymentRepo.getByUuid('p1'))!.debtRecordUuid, 'd1');
    });

    test('dua pembayaran bertahap tidak boleh melebihi sisa', () async {
      await openRepo(
        records: [_record(uuid: 'd1', type: DebtType.debt)],
      );

      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 60000),
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p2', recordUuid: 'd1', amount: 40000),
      );
      // Sisa sudah 0 — pembayaran berikutnya harus ditolak di dalam writeTxn.
      await expectLater(
        paymentRepo.addPayment(
          _payment(uuid: 'p3', recordUuid: 'd1', amount: 1),
        ),
        throwsA(
          isA<DebtPaymentException>().having(
            (e) => e.message,
            'message',
            'Catatan sudah lunas',
          ),
        ),
      );
      expect(await paymentRepo.getAllPayments(), hasLength(2));
    });

    test('pembayaran pada catatan lunas ditolak', () async {
      await openRepo(
        records: [
          _record(uuid: 'd1', type: DebtType.debt, initialAmount: 50000),
        ],
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 50000),
      );

      await expectLater(
        paymentRepo.addPayment(
          _payment(uuid: 'p2', recordUuid: 'd1', amount: 10000),
        ),
        throwsA(isA<DebtPaymentException>()),
      );
    });

    test('edit nominal dihitung tanpa memasukkan pembayaran sendiri', () async {
      await openRepo(
        records: [
          _record(uuid: 'd1', type: DebtType.debt, initialAmount: 100000),
        ],
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 60000),
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p2', recordUuid: 'd1', amount: 30000),
      );

      // p2 boleh dinaikkan sampai sisa 40rb (100rb − 60rb pembayaran lain).
      final editable = (await paymentRepo.getByUuid('p2'))!..amount = 40000;
      await paymentRepo.updatePayment(editable);
      expect((await paymentRepo.getByUuid('p2'))!.amount, 40000);

      final tooMuch = (await paymentRepo.getByUuid('p2'))!..amount = 41000;
      await expectLater(
        paymentRepo.updatePayment(tooMuch),
        throwsA(
          isA<DebtPaymentException>().having(
            (e) => e.message,
            'message',
            'Pembayaran melebihi sisa nominal catatan',
          ),
        ),
      );
      expect(
        (await paymentRepo.getByUuid('p2'))!.amount,
        40000,
        reason: 'gagal edit tidak mengubah data tersimpan',
      );
    });

    test('edit memperbarui updatedAt', () async {
      await openRepo(
        records: [_record(uuid: 'd1', type: DebtType.debt)],
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 10000),
      );
      final before = (await paymentRepo.getByUuid('p1'))!;
      final beforeUpdatedAt = before.updatedAt;

      await Future<void>.delayed(const Duration(milliseconds: 5));
      final updated = before..amount = 20000;
      await paymentRepo.updatePayment(updated);

      final after = (await paymentRepo.getByUuid('p1'))!;
      expect(after.amount, 20000);
      expect(after.updatedAt.isAfter(beforeUpdatedAt), isTrue);
    });

    test('pembayaran dengan dompet tak dikenal ditolak repository', () async {
      await openRepo(
        records: [
          _record(
            uuid: 'd1',
            type: DebtType.debt,
            mode: DebtRecordMode.linkedWallet,
            walletUuid: 'a',
          ),
        ],
      );
      await putWallets([_wallet('a', 'Tunai')]);

      await expectLater(
        paymentRepo.addPayment(
          _payment(
            uuid: 'p1',
            recordUuid: 'd1',
            amount: 10000,
            mode: DebtPaymentMode.linkedWallet,
            walletUuid: 'hilang',
          ),
        ),
        throwsA(isA<DebtPaymentException>()),
      );
      expect(await paymentRepo.getAllPayments(), isEmpty);
    });

    test('pembayaran pada catatan terarsip ditolak', () async {
      await openRepo(
        records: [_record(uuid: 'd1', type: DebtType.debt, isArchived: true)],
      );

      await expectLater(
        paymentRepo.addPayment(
          _payment(uuid: 'p1', recordUuid: 'd1', amount: 10000),
        ),
        throwsA(
          isA<DebtPaymentException>().having(
            (e) => e.message,
            'message',
            contains('diarsipkan'),
          ),
        ),
      );
    });

    test('pembayaran pada catatan tak dikenal ditolak', () async {
      await openRepo();
      await expectLater(
        paymentRepo.addPayment(
          _payment(uuid: 'p1', recordUuid: 'tidak-ada', amount: 10000),
        ),
        throwsA(
          isA<DebtPaymentException>().having(
            (e) => e.message,
            'message',
            'Catatan tidak ditemukan',
          ),
        ),
      );
    });

    test('hapus pembayaran menjaga relasi catatan', () async {
      await openRepo(
        records: [_record(uuid: 'd1', type: DebtType.debt)],
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 10000),
      );

      await paymentRepo.deletePayment('p1');

      expect(await paymentRepo.getAllPayments(), isEmpty);
      expect(await paymentRepo.getPaymentsForRecord('d1'), isEmpty);
      expect(await recordRepo.getByUuid('d1'), isNotNull);
      // Hapus dua kali aman (idempoten).
      await paymentRepo.deletePayment('p1');
      expect(await paymentRepo.getAllPayments(), isEmpty);
    });

    test('catatan dengan pembayaran tidak bisa diedit', () async {
      await openRepo(
        records: [
          _record(uuid: 'd1', type: DebtType.debt, initialAmount: 100000),
        ],
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 10000),
      );

      final stored = (await recordRepo.getByUuid('d1'))!;
      await expectLater(
        recordRepo.updateDebt(stored..personName = 'Diubah'),
        throwsA(isA<StateError>()),
      );
      expect((await recordRepo.getByUuid('d1'))!.personName, 'Budi');
    });

    test('catatan lunas tetap berada di riwayat', () async {
      await openRepo(
        records: [
          _record(uuid: 'd1', type: DebtType.debt, initialAmount: 50000),
        ],
      );
      await paymentRepo.addPayment(
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 50000),
      );

      final records = await recordRepo.getAllDebts();
      expect(records, hasLength(1), reason: 'tidak ada penghapusan');
      final paid = buildPaidTotals(await paymentRepo.getAllPayments());
      expect(paid['d1'], 50000);
      expect(
        computeDebtStatus(initialAmount: 50000, paidAmount: paid['d1']!),
        DebtStatus.lunas,
      );
      expect(
        debtRemainingAmount(initialAmount: 50000, paidAmount: paid['d1']!),
        0,
      );
      expect(canEditDebt(paidAmount: paid['d1']!), isFalse);
    });
  });

  group('total pembayaran per catatan', () {
    test('buildPaidTotals menjumlahkan per catatan', () {
      final totals = buildPaidTotals([
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 30000),
        _payment(uuid: 'p2', recordUuid: 'd1', amount: 20000),
        _payment(uuid: 'p3', recordUuid: 'r1', amount: 10000),
      ]);

      expect(totals['d1'], 50000);
      expect(totals['r1'], 10000);
      expect(totals.length, 2);
    });

    test('ringkasan memakai total pembayaran untuk sisa', () {
      final records = [
        _record(uuid: 'd1', type: DebtType.debt, initialAmount: 100000),
        _record(uuid: 'd2', type: DebtType.debt, initialAmount: 50000),
      ];
      final totals = buildPaidTotals([
        _payment(uuid: 'p1', recordUuid: 'd1', amount: 40000),
      ]);

      final summary = summarizeDebts(records, totals);
      expect(summary.totalDebtRemaining, 60000 + 50000);
      expect(summary.activeDebtCount, 2);
    });
  });
}
