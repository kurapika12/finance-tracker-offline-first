import '../data/models/debt_payment_model.dart';
import '../data/models/debt_record_model.dart';

/// Status pelunasan sebuah catatan utang/piutang.
///
/// Diturunkan dari nominal awal dan total pembayaran yang valid — **tidak**
/// pernah disimpan di database (lihat `docs/DECISIONS.md` ADR-011).
enum DebtStatus {
  /// Belum ada pembayaran sama sekali.
  belumDibayar,

  /// Sudah ada pembayaran tapi masih ada sisa.
  sebagian,

  /// Seluruh nominal sudah dibayar.
  lunas,
}

/// Hitung status dari nominal awal + total pembayaran valid.
///
/// `paidAmount` = Σ pembayaran catatan tersebut (lihat [buildPaidTotals]).
/// Default `0` → `belumDibayar` untuk catatan tanpa pembayaran.
DebtStatus computeDebtStatus({
  required double initialAmount,
  double paidAmount = 0,
}) {
  if (paidAmount <= 0) return DebtStatus.belumDibayar;
  if (paidAmount >= initialAmount) return DebtStatus.lunas;
  return DebtStatus.sebagian;
}

/// Sisa kewajiban/tagihan (tidak pernah negatif).
double debtRemainingAmount({
  required double initialAmount,
  double paidAmount = 0,
}) {
  final remaining = initialAmount - paidAmount;
  return remaining > 0 ? remaining : 0;
}

/// Catatan hanya boleh diedit selama belum ada pembayaran — agar riwayat
/// pembayaran tidak merusak catatan awal (nominal awal adalah batas atas
/// seluruh pembayaran).
bool canEditDebt({required double paidAmount}) => paidAmount <= 0;

/// Total pembayaran valid per catatan: `DebtRecord.uuid` → Σ `amount`.
///
/// Satu kali pemindaian O(n) untuk seluruh daftar; hasilnya dipakai bersama
/// oleh halaman daftar, detail, dan profil.
Map<String, double> buildPaidTotals(Iterable<DebtPayment> payments) {
  final totals = <String, double>{};
  for (final payment in payments) {
    totals[payment.debtRecordUuid] =
        (totals[payment.debtRecordUuid] ?? 0) + payment.amount;
  }
  return totals;
}

/// Ringkasan daftar catatan untuk halaman Utang & Piutang.
class DebtSummary {
  const DebtSummary({
    required this.activeDebtCount,
    required this.activeReceivableCount,
    required this.unpaidDebtCount,
    required this.unpaidReceivableCount,
    required this.totalDebtRemaining,
    required this.totalReceivableRemaining,
  });

  final int activeDebtCount;
  final int activeReceivableCount;

  /// Catatan utang aktif yang **belum lunas** (sisa > 0).
  final int unpaidDebtCount;

  /// Catatan piutang aktif yang **belum lunas** (sisa > 0).
  final int unpaidReceivableCount;

  final double totalDebtRemaining;
  final double totalReceivableRemaining;

  int get activeCount => activeDebtCount + activeReceivableCount;

  /// Jumlah catatan aktif (utang + piutang) yang belum lunas.
  int get unpaidCount => unpaidDebtCount + unpaidReceivableCount;

  /// Total sisa kewajiban seluruh catatan aktif (utang + piutang).
  double get totalRemaining => totalDebtRemaining + totalReceivableRemaining;
}

/// Ringkasan catatan **aktif** (belum diarsipkan).
///
/// Sisa nominal dihitung dengan total pembayaran masing-masing catatan dari
/// `paidTotals` (hasil [buildPaidTotals]); tanpa map → dianggap belum ada
/// pembayaran. Arsip tidak ikut dihitung sebagai aktif, tapi tetap
/// tersimpan di daftar riwayat arsip.
///
/// Dipakai bersama oleh halaman Utang & Piutang, Dashboard, dan Analisa —
/// satu perhitungan untuk semua tampilan (ADR-017).
DebtSummary summarizeDebts(
  Iterable<DebtRecord> records, [
  Map<String, double> paidTotals = const {},
]) {
  var debtCount = 0;
  var receivableCount = 0;
  var unpaidDebtCount = 0;
  var unpaidReceivableCount = 0;
  var debtRemaining = 0.0;
  var receivableRemaining = 0.0;

  for (final record in records) {
    if (record.isArchived) continue;
    final remaining = debtRemainingAmount(
      initialAmount: record.initialAmount,
      paidAmount: paidTotals[record.uuid] ?? 0,
    );
    if (record.type == DebtType.debt) {
      debtCount++;
      debtRemaining += remaining;
      if (remaining > 0) unpaidDebtCount++;
    } else {
      receivableCount++;
      receivableRemaining += remaining;
      if (remaining > 0) unpaidReceivableCount++;
    }
  }

  return DebtSummary(
    activeDebtCount: debtCount,
    activeReceivableCount: receivableCount,
    unpaidDebtCount: unpaidDebtCount,
    unpaidReceivableCount: unpaidReceivableCount,
    totalDebtRemaining: debtRemaining,
    totalReceivableRemaining: receivableRemaining,
  );
}
