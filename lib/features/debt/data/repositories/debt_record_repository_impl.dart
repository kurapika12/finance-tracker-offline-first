import 'package:isar_community/isar.dart';
import '../../domain/debt_repository.dart';
import '../models/debt_payment_model.dart';
import '../models/debt_record_model.dart';

class DebtRecordRepositoryImpl implements DebtRepository {
  final Isar isar;

  DebtRecordRepositoryImpl(this.isar);

  @override
  Future<void> addDebt(DebtRecord record) async {
    // Satu writeTxn = atomik. Karena saldo dompet diturunkan dari catatan ini
    // (bukan disimpan per dompet), dampak saldo ikut berubah bersamaan.
    await isar.writeTxn(() async {
      await isar.debtRecords.put(record);
    });
  }

  @override
  Future<void> updateDebt(DebtRecord record) async {
    await isar.writeTxn(() async {
      // Catatan dengan riwayat pembayaran tidak boleh diedit: nominal awal
      // adalah batas atas seluruh pembayaran — mengubahnya bisa membuat total
      // pembayaran melebihi nominal (M4). Cek di dalam writeTxn yang sama
      // agar tidak balapan dengan pembayaran yang baru masuk.
      final paymentCount = await isar.debtPayments
          .filter()
          .debtRecordUuidEqualTo(record.uuid)
          .count();
      if (paymentCount > 0) {
        throw StateError('Catatan dengan pembayaran tidak bisa diedit');
      }
      record.updatedAt = DateTime.now();
      await isar.debtRecords.put(record);
    });
  }

  @override
  Future<void> setArchived(String uuid, {required bool archived}) async {
    await isar.writeTxn(() async {
      final target = await isar.debtRecords
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target == null || target.isArchived == archived) return;
      target
        ..isArchived = archived
        ..updatedAt = DateTime.now();
      await isar.debtRecords.put(target);
    });
  }

  @override
  Future<List<DebtRecord>> getAllDebts() {
    return isar.debtRecords.where().sortByBorrowedAtDesc().findAll();
  }

  @override
  Future<DebtRecord?> getByUuid(String uuid) {
    return isar.debtRecords.filter().uuidEqualTo(uuid).findFirst();
  }
}
