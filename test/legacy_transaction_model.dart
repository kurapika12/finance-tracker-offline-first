import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:isar_community/isar.dart';

part 'legacy_transaction_model.g.dart';

/// Skema transaksi SEBELUM M1 (tanpa `walletUuid`).
///
/// Dipakai untuk memverifikasi bahwa database lama tetap terbaca setelah
/// aplikasi di-upgrade ke skema Multi-Wallet. Nama collection sengaja sama
/// dengan `TransactionModel` agar Isar memperlakukan file yang sama.
@collection
@Name('TransactionModel')
class LegacyTransactionModel {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true)
  late String uuid;

  @enumerated
  late TransactionType type;
  late double amount;
  late String category;
  String? note;
  late DateTime date;

  @enumerated
  SyncStatus syncStatus = SyncStatus.pending;

  late DateTime createdAt;
  late DateTime updatedAt;
}
