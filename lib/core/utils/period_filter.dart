/// Filter periode bersama untuk Dashboard & halaman Analisa (M5).
///
/// Satu enum + satu resolver batas tanggal dipakai kedua halaman agar
/// angka pemasukan/pengeluaran tidak pernah berbeda hanya karena halaman
/// berbeda (lihat `docs/DECISIONS.md` ADR-016). Murni tanpa Flutter/Riverpod
/// agar bisa diuji langsung.
enum PeriodFilter {
  /// Hari ini (00:00 sampai akhir hari).
  today,

  /// 7 hari terakhir termasuk hari ini.
  last7Days,

  /// Bulan berjalan dari tanggal 1 sampai akhir bulan.
  thisMonth,

  /// Bulan sebelumnya (lengkap, dari tanggal 1).
  lastMonth,

  /// Seluruh data yang pernah tercatat.
  allTime,
}

extension PeriodFilterLabel on PeriodFilter {
  /// Label tampilan yang dipakai chip filter di kedua halaman.
  String get label => switch (this) {
    PeriodFilter.today => 'Hari ini',
    PeriodFilter.last7Days => '7 hari terakhir',
    PeriodFilter.thisMonth => 'Bulan ini',
    PeriodFilter.lastMonth => 'Bulan lalu',
    PeriodFilter.allTime => 'Semua waktu',
  };
}

/// Rentang tanggal setengah terbuka `[start, end)`.
///
/// `end` selalu menunjuk awal hari **sesudah** hari terakhir periode sehingga
/// transaksi pukul 23:59 pada hari terakhir tetap ikut terhitung dan batas
/// hari tidak pernah bolong karena perbedaan waktu (lihat ADR-016).
class PeriodRange {
  const PeriodRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  /// Apakah [date] berada di dalam periode ini.
  bool contains(DateTime date) => !date.isBefore(start) && date.isBefore(end);

  /// Jumlah hari kalender yang **sudah berlalu** pada periode ini,
  /// dihitung sampai akhir hari ini (untuk rata-rata harian).
  ///
  /// Contoh: "Bulan ini" pada tanggal 6 → 6 hari; "Bulan lalu" (sudah
  /// selesai) → seluruh hari dalam bulan tersebut.
  int elapsedDayCount(DateTime now) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final upper = end.isBefore(tomorrow) ? end : tomorrow;
    if (!upper.isAfter(start)) return 1;
    return upper.difference(start).inDays;
  }
}

/// Selesaikan [filter] menjadi rentang tanggal berdasarkan [now].
///
/// Semua batas dihitung dari awal hari (lokal) — tidak ada sisa jam/detik
/// yang membuat hasil Dashboard dan Analisa berbeda.
PeriodRange resolvePeriodRange(PeriodFilter filter, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  return switch (filter) {
    PeriodFilter.today => PeriodRange(
      start: today,
      end: DateTime(today.year, today.month, today.day + 1),
    ),
    PeriodFilter.last7Days => PeriodRange(
      start: DateTime(today.year, today.month, today.day - 6),
      end: DateTime(today.year, today.month, today.day + 1),
    ),
    PeriodFilter.thisMonth => PeriodRange(
      start: DateTime(today.year, today.month, 1),
      end: DateTime(today.year, today.month + 1, 1),
    ),
    PeriodFilter.lastMonth => PeriodRange(
      start: DateTime(today.year, today.month - 1, 1),
      end: DateTime(today.year, today.month, 1),
    ),
    PeriodFilter.allTime => PeriodRange(
      start: DateTime(1970),
      end: DateTime(9999, 12, 31),
    ),
  };
}

/// Rentang setara pada periode **sebelumnya** (untuk tren).
///
/// `null` untuk [PeriodFilter.allTime] — tidak ada periode pendahulu yang
/// setara dengan "seluruh waktu".
PeriodRange? resolvePreviousRange(PeriodFilter filter, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  return switch (filter) {
    PeriodFilter.today => PeriodRange(
      start: DateTime(today.year, today.month, today.day - 1),
      end: today,
    ),
    PeriodFilter.last7Days => PeriodRange(
      start: DateTime(today.year, today.month, today.day - 13),
      end: DateTime(today.year, today.month, today.day - 6),
    ),
    PeriodFilter.thisMonth => PeriodRange(
      start: DateTime(today.year, today.month - 1, 1),
      end: DateTime(today.year, today.month, 1),
    ),
    PeriodFilter.lastMonth => PeriodRange(
      start: DateTime(today.year, today.month - 2, 1),
      end: DateTime(today.year, today.month - 1, 1),
    ),
    PeriodFilter.allTime => null,
  };
}
