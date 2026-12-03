import 'package:finance_tracker/features/transfer/domain/transfer_validation.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:flutter_test/flutter_test.dart';

WalletModel _wallet({
  required String uuid,
  required String name,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.cash
    ..initialBalance = 0
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  final available = [
    _wallet(uuid: 'bsi', name: 'BSI'),
    _wallet(uuid: 'dana', name: 'DANA'),
    _wallet(uuid: 'arsip', name: 'Lama', isArchived: true),
  ];

  group('validateTransfer', () {
    test('dompet asal wajib dipilih', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: null,
        toWalletUuid: 'dana',
        amount: 10000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, 'Pilih dompet asal');
    });

    test('dompet tujuan wajib dipilih', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: 'bsi',
        toWalletUuid: null,
        amount: 10000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, 'Pilih dompet tujuan');
    });

    test('transfer ke dompet yang sama ditolak', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: 'bsi',
        toWalletUuid: 'bsi',
        amount: 10000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('tidak boleh sama'));
    });

    test('nominal nol ditolak', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: 'bsi',
        toWalletUuid: 'dana',
        amount: 0,
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('lebih besar dari nol'));
    });

    test('nominal negatif ditolak', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: 'bsi',
        toWalletUuid: 'dana',
        amount: -500,
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('lebih besar dari nol'));
    });

    test('nominal null ditolak', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: 'bsi',
        toWalletUuid: 'dana',
        amount: null,
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('lebih besar dari nol'));
    });

    test('dompet di luar daftar (mis. arsip) ditolak', () {
      final result = validateTransfer(
        availableWallets: available.where((w) => !w.isArchived).toList(),
        fromWalletUuid: 'bsi',
        toWalletUuid: 'arsip',
        amount: 10000,
      );
      expect(result.isValid, isFalse);
      expect(result.error, contains('arsipkan'));
    });

    test('transfer valid diterima beserta kedua dompetnya', () {
      final result = validateTransfer(
        availableWallets: available,
        fromWalletUuid: 'bsi',
        toWalletUuid: 'dana',
        amount: 100000,
      );
      expect(result.isValid, isTrue);
      expect(result.error, isNull);
      expect(result.fromWallet!.uuid, 'bsi');
      expect(result.toWallet!.uuid, 'dana');
    });
  });

  group('parseTransferAmount', () {
    test('format ribuan dibersihkan', () {
      expect(parseTransferAmount('100.000'), 100000);
      expect(parseTransferAmount('1.000.000'), 1000000);
    });

    test('nilai tidak valid mengembalikan null', () {
      expect(parseTransferAmount(''), isNull);
      expect(parseTransferAmount('abc'), isNull);
      expect(parseTransferAmount('0'), isNull);
      expect(parseTransferAmount('-1000'), isNull);
    });
  });
}
