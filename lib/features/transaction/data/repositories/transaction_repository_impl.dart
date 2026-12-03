import 'package:isar_community/isar.dart';
import '../models/transaction_model.dart';
import '../../domain/transaction_repository.dart';
import '../../../wallet/data/services/wallet_migration.dart';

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

  @override
  Future<int> importTransactions(List<TransactionModel> remote) async {
    if (remote.isEmpty) return 0;

    // Data dari Sheet tidak membawa dompet; pastikan selalu ada dompet
    // default untuk menampung baris baru tanpa dompet.
    final fallback = await WalletMigration.ensureActiveWallet(isar);

    var changed = 0;
    await isar.writeTxn(() async {
      for (final item in remote) {
        if (item.walletUuid == null || item.walletUuid!.isEmpty) {
          item.walletUuid = fallback.uuid;
        }

        final existing = await isar.transactionModels
            .filter()
            .uuidEqualTo(item.uuid)
            .findFirst();

        if (existing == null) {
          item.isarId = Isar.autoIncrement;
          item.syncStatus = SyncStatus.synced;
          await isar.transactionModels.put(item);
          changed++;
          continue;
        }

        // Pemilik dompet transaksi lokal tidak pernah ditimpa oleh import.
        // Baris lama tanpa dompet ikut dihubungkan ke dompet fallback.
        existing.walletUuid ??= fallback.uuid;

        // Perubahan lokal yang belum terkirim selalu menang.
        if (existing.syncStatus != SyncStatus.synced) continue;

        // Deteksi edit manual di Sheet (updatedAt bisa tidak ikut berubah),
        // sekaligus tetap menerima perubahan versi yang lebih baru.
        final contentChanged =
            existing.type != item.type ||
            existing.amount != item.amount ||
            existing.category != item.category ||
            existing.note != item.note ||
            existing.date != item.date;
        if (!contentChanged && !item.updatedAt.isAfter(existing.updatedAt)) {
          continue;
        }

        existing
          ..type = item.type
          ..amount = item.amount
          ..category = item.category
          ..note = item.note
          ..date = item.date
          ..createdAt = item.createdAt
          ..updatedAt = item.updatedAt
          ..syncStatus = SyncStatus.synced;
        await isar.transactionModels.put(existing);
        changed++;
      }
    });
    return changed;
  }
}
