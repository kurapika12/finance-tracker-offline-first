import 'package:isar_community/isar.dart';
import '../../domain/debt_repository.dart';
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
