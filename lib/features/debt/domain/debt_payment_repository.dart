import '../data/models/debt_payment_model.dart';

/// Akses data pembayaran utang/piutang (M4).
///
/// Pembayaran adalah koleksi terpisah dari `DebtRecord`: satu catatan boleh
/// punya banyak pembayaran, dan pembayaran bukan transaksi/transfer biasa.
abstract class DebtPaymentRepository {
  /// Simpan pembayaran baru — atomik dan tervalidasi ulang di dalam
  /// `writeTxn` (cegah saldo sisa terlewat saat dua pembayaran bersamaan).
  Future<void> addPayment(DebtPayment payment);

  /// Perbarui pembayaran — perhitungan sisa memakai Σ pembayaran lain
  /// (pembayaran ini sendiri dikeluarkan dari perhitungan).
  Future<void> updatePayment(DebtPayment payment);

  /// Hapus pembayaran (irreversible, konfirmasi dari UI).
  Future<void> deletePayment(String uuid);

  /// Seluruh pembayaran, terbaru dahulu (tanggal pembayaran).
  Future<List<DebtPayment>> getAllPayments();

  /// Pembayaran milik satu catatan (relasi via `debtRecordUuid`).
  Future<List<DebtPayment>> getPaymentsForRecord(String debtRecordUuid);

  Future<DebtPayment?> getByUuid(String uuid);
}
