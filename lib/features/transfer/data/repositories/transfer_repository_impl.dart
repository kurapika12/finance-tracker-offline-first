import 'package:isar_community/isar.dart';
import '../models/transfer_model.dart';
import '../../domain/transfer_repository.dart';

class TransferRepositoryImpl implements TransferRepository {
  final Isar isar;

  TransferRepositoryImpl(this.isar);

  @override
  Future<void> addTransfer(TransferModel transfer) async {
    // Satu writeTxn = atomik: record transfer ditulis utuh atau tidak sama
    // sekali. Karena saldo dompet diturunkan dari transfer ini (bukan disimpan
    // per dompet), kedua sisi otomatis berubah bersamaan.
    await isar.writeTxn(() async {
      await isar.transferModels.put(transfer);
    });
  }

  @override
  Future<void> updateTransfer(TransferModel transfer) async {
    await isar.writeTxn(() async {
      transfer.updatedAt = DateTime.now();
      await isar.transferModels.put(transfer);
    });
  }

  @override
  Future<void> deleteTransfer(String uuid) async {
    await isar.writeTxn(() async {
      final target = await isar.transferModels
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target != null) {
        await isar.transferModels.delete(target.isarId);
      }
    });
  }

  @override
  Future<List<TransferModel>> getAllTransfers() {
    return isar.transferModels.where().sortByDateDesc().findAll();
  }

  @override
  Future<TransferModel?> getByUuid(String uuid) {
    return isar.transferModels.filter().uuidEqualTo(uuid).findFirst();
  }
}
