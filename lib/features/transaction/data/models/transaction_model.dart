import 'package:isar_community/isar.dart';
part 'transaction_model.g.dart';

enum TransactionType { income, expense }

enum SyncStatus { pending, synced, failed }

@collection
class TransactionModel {
  Id isarId = Isar.autoIncrement; // wajib ada utk Isar, bukan primary key logis

  @Index(unique: true)
  late String uuid; // primary key logis untuk sync

  @enumerated
  late TransactionType type;
  late double amount;
  late String category;

  /// UUID dompet pemilik transaksi. Nullable agar data lama tetap dapat
  /// dibuka sebelum migrasi aplikasi menghubungkannya ke dompet default.
  @Index()
  String? walletUuid;

  String? note;
  late DateTime date;

  @enumerated
  SyncStatus syncStatus = SyncStatus.pending;

  late DateTime createdAt;
  late DateTime updatedAt;
}
