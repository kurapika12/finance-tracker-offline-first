import 'package:isar_community/isar.dart';
import '../../../wallet/data/models/wallet_model.dart';
import '../../domain/debt_payment_repository.dart';
import '../../domain/debt_payment_validation.dart';
import '../models/debt_payment_model.dart';
import '../models/debt_record_model.dart';

class DebtPaymentRepositoryImpl implements DebtPaymentRepository {
  final Isar isar;

  DebtPaymentRepositoryImpl(this.isar);

  /// Σ pembayaran catatan, **dihitung di dalam `writeTxn`** agar dua
  /// pembayaran bersamaan tidak bisa sama-sama lolos cek sisa nominal
  /// (Isar memblokir writeTxn lain sampai selesai).
  Future<double> _sumOtherPayments(
    String debtRecordUuid, [
    String? excludeUuid,
  ]) async {
    final payments = await isar.debtPayments
        .filter()
        .debtRecordUuidEqualTo(debtRecordUuid)
        .findAll();
    var total = 0.0;
    for (final payment in payments) {
      if (payment.uuid == excludeUuid) continue;
      total += payment.amount;
    }
    return total;
  }

  /// Pemeriksaan yang sama dengan form UI (fungsi domain murni), dipanggil
  /// ulang di sini karena data di database bisa berubah sejak UI dibuka.
  void _validate({
    required DebtPayment payment,
    required DebtRecord record,
    required double otherPaymentsTotal,
    required List<WalletModel> availableWallets,
  }) {
    final result = validateDebtPayment(
      availableWallets: availableWallets,
      mode: payment.mode,
      initialAmount: record.initialAmount,
      otherPaymentsTotal: otherPaymentsTotal,
      recordArchived: record.isArchived,
      amount: payment.amount,
      walletUuid: payment.walletUuid,
    );
    if (!result.isValid) {
      throw DebtPaymentException(result.error!);
    }
  }

  /// Dompet yang boleh dipakai saat menyimpan: dompet aktif + dompet yang
  /// sudah menaungi pembayaran ini (agar edit pembayaran lama tetap sah).
  Future<List<WalletModel>> _availableWallets(String? currentWalletUuid) async {
    final wallets = await isar.walletModels
        .filter()
        .isArchivedEqualTo(false)
        .findAll();
    if (currentWalletUuid != null && currentWalletUuid.isNotEmpty) {
      final current = await isar.walletModels
          .filter()
          .uuidEqualTo(currentWalletUuid)
          .findFirst();
      if (current != null && !wallets.any((w) => w.uuid == current.uuid)) {
        wallets.add(current);
      }
    }
    return wallets;
  }

  @override
  Future<void> addPayment(DebtPayment payment) async {
    await isar.writeTxn(() async {
      final record = await isar.debtRecords
          .filter()
          .uuidEqualTo(payment.debtRecordUuid)
          .findFirst();
      if (record == null) {
        throw const DebtPaymentException('Catatan tidak ditemukan');
      }
      final otherTotal = await _sumOtherPayments(payment.debtRecordUuid);
      _validate(
        payment: payment,
        record: record,
        otherPaymentsTotal: otherTotal,
        availableWallets: await _availableWallets(payment.walletUuid),
      );
      await isar.debtPayments.put(payment);
    });
  }

  @override
  Future<void> updatePayment(DebtPayment payment) async {
    await isar.writeTxn(() async {
      final record = await isar.debtRecords
          .filter()
          .uuidEqualTo(payment.debtRecordUuid)
          .findFirst();
      if (record == null) {
        throw const DebtPaymentException('Catatan tidak ditemukan');
      }
      // Sisa dihitung dari pembayaran LAIN (pembayaran ini dikeluarkan) —
      // tanpa itu, edit nominal sendiri selalu dianggap melebihi sisa.
      final otherTotal = await _sumOtherPayments(
        payment.debtRecordUuid,
        payment.uuid,
      );
      _validate(
        payment: payment,
        record: record,
        otherPaymentsTotal: otherTotal,
        availableWallets: await _availableWallets(payment.walletUuid),
      );
      payment.updatedAt = DateTime.now();
      await isar.debtPayments.put(payment);
    });
  }

  @override
  Future<void> deletePayment(String uuid) async {
    await isar.writeTxn(() async {
      final target = await isar.debtPayments
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target == null) return;
      await isar.debtPayments.delete(target.isarId);
    });
  }

  @override
  Future<List<DebtPayment>> getAllPayments() {
    return isar.debtPayments.where().sortByDateDesc().findAll();
  }

  @override
  Future<List<DebtPayment>> getPaymentsForRecord(String debtRecordUuid) {
    return isar.debtPayments
        .filter()
        .debtRecordUuidEqualTo(debtRecordUuid)
        .sortByDateDesc()
        .findAll();
  }

  @override
  Future<DebtPayment?> getByUuid(String uuid) {
    return isar.debtPayments.filter().uuidEqualTo(uuid).findFirst();
  }
}
