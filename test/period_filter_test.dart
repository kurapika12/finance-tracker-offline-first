import 'package:finance_tracker/core/utils/period_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('label filter periode', () {
    test('label sesuai enum untuk chip Dashboard & Analisa', () {
      expect(PeriodFilter.today.label, 'Hari ini');
      expect(PeriodFilter.last7Days.label, '7 hari terakhir');
      expect(PeriodFilter.thisMonth.label, 'Bulan ini');
      expect(PeriodFilter.lastMonth.label, 'Bulan lalu');
      expect(PeriodFilter.allTime.label, 'Semua waktu');
    });
  });

  group('resolvePeriodRange — batas hari benar', () {
    final now = DateTime(2026, 12, 6, 15, 30, 45); // Sabtu, 6 Des 2026

    test('hari ini: 00:00 hari ini sampai awal hari besok', () {
      final range = resolvePeriodRange(PeriodFilter.today, now: now);
      expect(range.start, DateTime(2026, 12, 6));
      expect(range.end, DateTime(2026, 12, 7));
      expect(range.contains(DateTime(2026, 12, 6, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 12, 6, 23, 59, 59)), isTrue);
      expect(range.contains(DateTime(2026, 12, 5, 23, 59, 59)), isFalse);
      expect(range.contains(DateTime(2026, 12, 7, 0, 0)), isFalse);
      expect(range.elapsedDayCount(now), 1);
    });

    test('7 hari terakhir: hari ini + 6 hari sebelumnya', () {
      final range = resolvePeriodRange(PeriodFilter.last7Days, now: now);
      expect(range.start, DateTime(2026, 11, 30));
      expect(range.end, DateTime(2026, 12, 7));
      expect(range.contains(DateTime(2026, 11, 30, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 11, 29, 23, 59)), isFalse);
      expect(range.contains(now), isTrue);
      expect(range.elapsedDayCount(now), 7);
    });

    test('bulan ini: tanggal 1 sampai akhir bulan', () {
      final range = resolvePeriodRange(PeriodFilter.thisMonth, now: now);
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2027, 1, 1));
      expect(range.contains(DateTime(2026, 12, 1, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 12, 31, 23, 59)), isTrue);
      expect(range.contains(DateTime(2026, 11, 30, 23, 59)), isFalse);
      // Hari yang sudah berlalu (6 Des) untuk rata-rata harian.
      expect(range.elapsedDayCount(now), 6);
    });

    test('bulan lalu: seluruh bulan sebelumnya tanpa bocor ke bulan ini', () {
      final range = resolvePeriodRange(PeriodFilter.lastMonth, now: now);
      expect(range.start, DateTime(2026, 11, 1));
      expect(range.end, DateTime(2026, 12, 1));
      expect(range.contains(DateTime(2026, 11, 1, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 11, 30, 23, 59, 59)), isTrue);
      expect(range.contains(DateTime(2026, 12, 1, 0, 0)), isFalse);
      expect(range.elapsedDayCount(now), 30);
    });

    test('semua waktu memuat data historis apa pun', () {
      final range = resolvePeriodRange(PeriodFilter.allTime, now: now);
      expect(range.contains(DateTime(2020, 1, 1)), isTrue);
      expect(range.contains(now), isTrue);
      expect(range.contains(DateTime(1969, 12, 31)), isFalse);
    });

    test('lintas tahun & bulan panjang tetap konsisten', () {
      final newYear = DateTime(2027, 1, 1, 8, 0);
      final range = resolvePeriodRange(PeriodFilter.thisMonth, now: newYear);
      expect(range.start, DateTime(2027, 1, 1));
      expect(range.end, DateTime(2027, 2, 1));
      expect(range.elapsedDayCount(newYear), 1);

      final feb = resolvePeriodRange(
        PeriodFilter.lastMonth,
        now: DateTime(2024, 3, 10),
      );
      expect(feb.start, DateTime(2024, 2, 1));
      expect(feb.end, DateTime(2024, 3, 1));
      expect(feb.elapsedDayCount(DateTime(2024, 3, 10)), 29); // 2024 kabisat
    });
  });

  group('resolvePreviousRange — pembanding tren', () {
    final now = DateTime(2026, 12, 6, 15, 30);

    test('hari ini dibandingkan dengan kemarin', () {
      final previous = resolvePreviousRange(PeriodFilter.today, now: now)!;
      expect(previous.start, DateTime(2026, 12, 5));
      expect(previous.end, DateTime(2026, 12, 6));
      expect(previous.contains(DateTime(2026, 12, 5, 12)), isTrue);
      expect(previous.contains(now), isFalse);
    });

    test('7 hari terakhir dibandingkan 7 hari sebelumnya', () {
      final previous = resolvePreviousRange(PeriodFilter.last7Days, now: now)!;
      expect(previous.start, DateTime(2026, 11, 23));
      expect(previous.end, DateTime(2026, 11, 30));
      expect(previous.contains(DateTime(2026, 11, 29)), isTrue);
      expect(previous.contains(DateTime(2026, 11, 30)), isFalse);
    });

    test('bulan ini dibandingkan bulan lalu', () {
      final previous = resolvePreviousRange(PeriodFilter.thisMonth, now: now)!;
      expect(previous.start, DateTime(2026, 11, 1));
      expect(previous.end, DateTime(2026, 12, 1));
    });

    test('bulan lalu dibandingkan bulan sebelumnya', () {
      final previous = resolvePreviousRange(PeriodFilter.lastMonth, now: now)!;
      expect(previous.start, DateTime(2026, 10, 1));
      expect(previous.end, DateTime(2026, 11, 1));
    });

    test('semua waktu tidak punya pembanding (null)', () {
      expect(resolvePreviousRange(PeriodFilter.allTime, now: now), isNull);
    });
  });
}
