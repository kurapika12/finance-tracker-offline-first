import 'package:isar_community/isar.dart';

part 'debt_payment_model.g.dart';

/// Mode pembayaran terhadap dompet.
///
/// Dipilih **secara independen** dari mode catatan awal
/// (`DebtRecordMode`): catatan tanpa dompet tetap bisa dibayar lewat dompet,
/// dan sebaliknya (lihat `docs/DECISIONS.md` ADR-013).
enum DebtPaymentMode {
  /// Terhubung dompet: saldo dompet ikut berubah sesuai jenis catatan
  /// (utang → berkurang, piutang → bertambah).
  linkedWallet,

  /// Tanpa dompet: hanya mencatat pembayaran, saldo tidak berubah.
  unlinkedWallet,
}

/// Satu pembayaran terhadap catatan utang/piutang.
///
/// Terpisah dari `DebtRecord` (satu catatan punya banyak pembayaran) dan dari
/// `TransactionModel`/`TransferModel`: pembayaran **bukan** pengeluaran
/// maupun pemasukan biasa — dampak saldo hanya melalui `debtPaymentIn` /
/// `debtPaymentOut` di `wallet_balance.dart` (ADR-014).
///
/// Sisa nominal **tidak** disimpan: selalu
/// `DebtRecord.initialAmount` − Σ pembayaran catatan tersebut (ADR-011).
@collection
class DebtPayment {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true)
  late String uuid;

  /// Relasi ke `DebtRecord.uuid` — UUID stabil, bukan nama maupun `isarId`.
  @Index()
  late String debtRecordUuid;

  /// Nominal pembayaran; selalu > 0 dan ≤ sisa nominal catatan.
  late double amount;

  /// Tanggal pembayaran.
  late DateTime date;

  @enumerated
  late DebtPaymentMode mode;

  /// `WalletModel.uuid` saat `mode == linkedWallet`, selain itu wajib `null`.
  ///
  /// Untuk utang: dompet **sumber** dana pembayaran.
  /// Untuk piutang: dompet **tujuan** penerimaan pembayaran.
  String? walletUuid;

  String? note;

  late DateTime createdAt;
  late DateTime updatedAt;
}
