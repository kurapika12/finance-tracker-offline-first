import 'package:isar_community/isar.dart';

part 'debt_record_model.g.dart';

/// Jenis catatan utang/piutang.
enum DebtType {
  /// Utang: pengguna meminjam uang dari orang lain.
  debt,

  /// Piutang: pengguna meminjamkan uang kepada orang lain.
  receivable,
}

/// Mode pencatatan terhadap dompet.
enum DebtRecordMode {
  /// Terhubung dompet: nominal ikut mengubah saldo dompet terkait
  /// (debt menambah, receivable mengurangi).
  linkedWallet,

  /// Tanpa dompet: hanya mencatat kewajiban/tagihan, saldo tidak berubah.
  unlinkedWallet,
}

/// Catatan utang/piutang — pinjam-meminjam uang langsung.
///
/// Terpisah dari `TransactionModel` dan `TransferModel`: catatan ini bukan
/// pemasukan/pengeluaran dan bukan transfer, sehingga tidak pernah masuk
/// laporan income/expense maupun perhitungan transfer.
///
/// Tidak ada bunga maupun denda (lihat `docs/DECISIONS.md` ADR-010).
/// Status pelunasan **tidak** disimpan — diturunkan dari `initialAmount` dan
/// total pembayaran (M4) oleh `debt_status.dart` (ADR-011).
@collection
class DebtRecord {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true)
  late String uuid;

  @enumerated
  late DebtType type;

  /// Nama orang yang terlibat (wajib diisi).
  late String personName;

  /// Nominal pinjaman awal; selalu > 0.
  late double initialAmount;

  /// Tanggal pinjaman.
  late DateTime borrowedAt;

  /// Jatuh tempo (opsional).
  DateTime? dueAt;

  String? note;

  @enumerated
  late DebtRecordMode mode;

  /// `WalletModel.uuid` saat `mode == linkedWallet`, selain itu `null`.
  ///
  /// Relasi memakai UUID yang stabil — bukan nama dompet — sehingga rename
  /// dompet tidak memutus catatan. Tidak pernah menyimpan saldo (saldo
  /// diturunkan, lihat `wallet_balance.dart`).
  String? walletUuid;

  /// Arsip menyembunyikan catatan dari daftar aktif **tanpa** menghapus
  /// histori dan tanpa mengubah dampak saldo (ADR-010).
  bool isArchived = false;

  late DateTime createdAt;
  late DateTime updatedAt;
}
