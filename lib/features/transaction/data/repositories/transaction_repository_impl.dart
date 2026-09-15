import 'package:isar_community/isar.dart';
import '../models/transaction_model.dart';
import '../../domain/transaction_repository.dart';

class TransactionRepositoryImpl implements TransactionRepository {
  final Isar isar;

  TransactionRepositoryImpl(this.isar);

  @override
  Future<void> addTransaction(TransactionModel transaction) async {
    await isar.writeTxn(() async {
      await isar.transactionModels.put(transaction);
    });
  }

  @override
  Future<void> updateTransaction(TransactionModel transaction) async {
    transaction.updatedAt = DateTime.now();
    await isar.writeTxn(() async {
      await isar.transactionModels.put(transaction); // put = upsert by isarId
    });
  }

  @override
  Future<void> updateSyncStatus(String uuid, SyncStatus status) async {
    await isar.writeTxn(() async {
      final target = await isar.transactionModels
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target != null) {
        target.syncStatus = status;
        // Sengaja tidak menyentuh updatedAt agar timestamp data tidak rusak.
        await isar.transactionModels.put(target);
      }
    });
  }

  @override
  Future<void> deleteTransaction(String uuid) async {
    await isar.writeTxn(() async {
      final target = await isar.transactionModels
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target != null) {
        await isar.transactionModels.delete(target.isarId);
      }
    });
  }

  @override
  Future<List<TransactionModel>> getAllTransactions() {
    return isar.transactionModels.where().sortByDateDesc().findAll();
  }

  @override
  Future<List<TransactionModel>> getPendingTransactions() {
    return isar.transactionModels
        .filter()
        .syncStatusEqualTo(SyncStatus.pending)
        .or()
        .syncStatusEqualTo(SyncStatus.failed)
        .sortByDateDesc()
        .findAll();
  }

  @override
  Future<TransactionModel?> getByUuid(String uuid) {
    return isar.transactionModels.filter().uuidEqualTo(uuid).findFirst();
  }
}
