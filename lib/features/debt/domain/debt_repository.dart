import '../data/models/debt_record_model.dart';

abstract class DebtRepository {
  Future<void> addDebt(DebtRecord record);
  Future<void> updateDebt(DebtRecord record);

  /// Tandai arsip / aktifkan kembali. Tidak ada penghapusan fisik di M3 —
  /// arsip menjaga histori tetap tersimpan.
  Future<void> setArchived(String uuid, {required bool archived});

  /// Seluruh catatan, terbaru dulu berdasarkan tanggal pinjaman.
  Future<List<DebtRecord>> getAllDebts();
  Future<DebtRecord?> getByUuid(String uuid);
}
