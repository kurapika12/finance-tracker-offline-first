import '../../../core/utils/period_filter.dart';
import '../data/models/transaction_model.dart';

/// Ringkasan pemasukan/pengeluaran dari **transaksi saja**.
///
/// Transfer, catatan utang/piutang, dan pembayaran utang/piutang bukan
/// `TransactionModel` sehingga tidak pernah ikut dihitung di sini (lihat
/// `docs/DECISIONS.md` ADR-017). Murni tanpa Isar/Flutter.
class TransactionSummary {
  const TransactionSummary({
    required this.income,
    required this.expense,
    required this.count,
  });

  final double income;
  final double expense;

  /// Jumlah transaksi yang masuk hitungan (setelah filter).
  final int count;

  /// Selisih pemasukan − pengeluaran (bisa negatif).
  double get net => income - expense;
}

/// Hasil filter + ringkasan dalam **satu kali** pemindaian O(n).
class FilteredTransactions {
  const FilteredTransactions({
    required this.transactions,
    required this.summary,
  });

  final List<TransactionModel> transactions;
  final TransactionSummary summary;
}

/// Filter transaksi lalu rangkum pemasukan/pengeluarannya sekaligus.
///
/// - [range] = batas periode `[start, end)`; `null` = semua waktu.
/// - [category] = filter kategori (tidak peka huruf besar/kecil); `null` = semua.
///
/// Satu pass dipakai bersama oleh Dashboard dan Analisa agar angka
/// "Masuk/Keluar/Selisih" selalu sama dengan isi daftar transaksi.
FilteredTransactions filterAndSummarize(
  Iterable<TransactionModel> transactions, {
  PeriodRange? range,
  String? category,
}) {
  final lowerCategory = category?.toLowerCase();
  final result = <TransactionModel>[];
  var income = 0.0;
  var expense = 0.0;

  for (final transaction in transactions) {
    if (range != null && !range.contains(transaction.date)) continue;
    if (lowerCategory != null &&
        transaction.category.toLowerCase() != lowerCategory) {
      continue;
    }
    result.add(transaction);
    if (transaction.type == TransactionType.income) {
      income += transaction.amount;
    } else {
      expense += transaction.amount;
    }
  }

  return FilteredTransactions(
    transactions: result,
    summary: TransactionSummary(
      income: income,
      expense: expense,
      count: result.length,
    ),
  );
}

/// Satu bucket tren (harian atau bulanan) untuk grafik sederhana.
class TrendBucket {
  const TrendBucket({
    required this.label,
    required this.income,
    required this.expense,
  });

  final String label;
  final double income;
  final double expense;
}

const _monthLabels = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// Susun bucket tren untuk grafik batang Analisa.
///
/// - Rentang ≤ 45 hari → bucket per hari (label angka tanggal).
/// - Rentang lebih panjang (mis. "Semua waktu") → bucket per bulan
///   (label bulan singkat), maksimal 12 bulan terakhir dalam rentang.
///
/// Hanya transaksi `income`/`expense` yang masuk; transfer tidak ada di
/// daftar ini sehingga tidak pernah memengaruhi grafik (ADR-017).
List<TrendBucket> buildTrendBuckets(
  Iterable<TransactionModel> transactions,
  PeriodRange range, {
  DateTime? now,
}) {
  final ref = now ?? DateTime.now();
  final rangeEnd = range.end;
  final daySpan = rangeEnd.difference(range.start).inDays;
  final useDaily = daySpan <= 45;

  if (useDaily) {
    final tomorrow = DateTime(ref.year, ref.month, ref.day + 1);
    final lastDay = rangeEnd.isBefore(tomorrow) ? rangeEnd : tomorrow;
    final buckets = <DateTime, List<double>>{}; // awal hari -> [in, out]
    final order = <DateTime>[];
    for (
      var day = range.start;
      day.isBefore(lastDay);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      final key = DateTime(day.year, day.month, day.day);
      buckets[key] = <double>[0, 0];
      order.add(key);
    }
    for (final transaction in transactions) {
      if (!range.contains(transaction.date)) continue;
      final date = transaction.date;
      final key = DateTime(date.year, date.month, date.day);
      final bucket = buckets[key];
      if (bucket == null) continue;
      if (transaction.type == TransactionType.income) {
        bucket[0] += transaction.amount;
      } else {
        bucket[1] += transaction.amount;
      }
    }
    return [
      for (final key in order)
        TrendBucket(
          label: '${key.day}',
          income: buckets[key]![0],
          expense: buckets[key]![1],
        ),
    ];
  }

  // Bucket bulanan: bulan yang benar-benar punya data dalam rentang
  // (maksimal 12 bulan terakhir) — data historis tetap tampil pada
  // "Semua waktu" tanpa membuat ratusan bucket kosong.
  final sums = <String, List<double>>{};
  for (final transaction in transactions) {
    if (!range.contains(transaction.date)) continue;
    final key = '${transaction.date.year}-${transaction.date.month}';
    final bucket = sums.putIfAbsent(key, () => <double>[0, 0]);
    if (transaction.type == TransactionType.income) {
      bucket[0] += transaction.amount;
    } else {
      bucket[1] += transaction.amount;
    }
  }
  final keys = sums.keys.toList()
    ..sort((a, b) {
      final pa = a.split('-');
      final pb = b.split('-');
      final va = int.parse(pa[0]) * 12 + int.parse(pa[1]);
      final vb = int.parse(pb[0]) * 12 + int.parse(pb[1]);
      return va.compareTo(vb);
    });
  final trimmed = keys.length > 12 ? keys.sublist(keys.length - 12) : keys;

  return [
    for (final key in trimmed)
      TrendBucket(
        label: _monthLabels[int.parse(key.split('-')[1]) - 1],
        income: sums[key]![0],
        expense: sums[key]![1],
      ),
  ];
}

/// Persentase perubahan dari [previous] ke [current].
///
/// `null` bila periode sebelumnya tidak punya data (menghindari
/// pembagian dengan nol) — UI menampilkan "—" tanpa angka palsu.
double? growthRate({required double current, required double previous}) {
  if (previous <= 0) return null;
  return (current - previous) / previous;
}
