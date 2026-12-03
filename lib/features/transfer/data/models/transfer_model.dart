import 'package:isar_community/isar.dart';

part 'transfer_model.g.dart';

/// Transfer antar-dompet.
///
/// Terpisah dari `TransactionModel`: transfer bukan pemasukan maupun
/// pengeluaran, sehingga tidak pernah masuk laporan income/expense dan tidak
/// mengubah total saldo seluruh dompet.
///
/// Tidak ada `syncStatus` — sinkronisasi transfer ke Google Sheets di luar
/// cakupan M2, jadi transfer bersifat lokal.
@collection
class TransferModel {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true)
  late String uuid;

  /// Dompet sumber dana.
  late String fromWalletUuid;

  /// Dompet tujuan dana.
  late String toWalletUuid;

  late double amount;

  late DateTime date;

  String? note;

  late DateTime createdAt;
  late DateTime updatedAt;
}
