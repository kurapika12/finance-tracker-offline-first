import 'package:finance_tracker/core/utils/period_filter.dart';
import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/domain/debt_status.dart';
import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/transaction/domain/transaction_summary.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionModel _tx({
  required String uuid,
  required TransactionType type,
  required double amount,
  required String category,
  required DateTime date,
}) {
  return TransactionModel()
    ..uuid = uuid
    ..type = type
    ..amount = amount
    ..category = category
    ..date = date
    ..createdAt = date
    ..updatedAt = date;
}

DebtRecord _record({
  required String uuid,
  required DebtType type,
  required double initialAmount,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 1);
  return DebtRecord()
    ..uuid = uuid
    ..type = type
    ..personName = 'Orang'
    ..initialAmount = initialAmount
    ..borrowedAt = now
    ..mode = DebtRecordMode.unlinkedWallet
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

DebtPayment _payment({
  required String uuid,
  required String debtRecordUuid,
  required double amount,
}) {
  final now = DateTime(2026, 2, 1);
  return DebtPayment()
    ..uuid = uuid
    ..debtRecordUuid = debtRecordUuid
    ..amount = amount
    ..date = now
    ..mode = DebtPaymentMode.unlinkedWallet
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  group('filterAndSummarize — hanya income & expense', () {
    final transactions = [
      _tx(
        uuid: 'i1',
        type: TransactionType.income,
        amount: 100000,
        category: 'Gaji',
        date: DateTime(2026, 12, 6, 9),
      ),
      _tx(
        uuid: 'e1',
        type: TransactionType.expense,
        amount: 30000,
        category: 'Makanan',
        date: DateTime(2026, 12, 6, 12),
      ),
      _tx(
        uuid: 'e2',
        type: TransactionType.expense,
        amount: 20000,
        category: 'Transportasi',
        date: DateTime(2026, 11, 20, 8),
      ),
    ];

    test('menjumlahkan income & expense dan menghitung selisih', () {
      final result = filterAndSummarize(transactions);
      expect(result.summary.income, 100000);
      expect(result.summary.expense, 50000);
      expect(result.summary.net, 50000);
      expect(result.summary.count, 3);
      expect(result.transactions.length, 3);
    });

    test('filter periode hanya memuat transaksi dalam rentang', () {
      final range = resolvePeriodRange(
        PeriodFilter.thisMonth,
        now: DateTime(2026, 12, 6),
      );
      final result = filterAndSummarize(transactions, range: range);
      expect(result.summary.count, 2);
      expect(result.summary.income, 100000);
      expect(result.summary.expense, 30000);
      expect(result.summary.net, 70000);
    });

    test('filter kategori tidak peka huruf besar/kecil', () {
      final result = filterAndSummarize(transactions, category: 'makanan');
      expect(result.summary.count, 1);
      expect(result.summary.expense, 30000);
      expect(result.summary.income, 0);
      expect(result.transactions.single.uuid, 'e1');
    });

    test('periode + kategori digabungkan', () {
      final range = resolvePeriodRange(
        PeriodFilter.thisMonth,
        now: DateTime(2026, 12, 6),
      );
      final result = filterAndSummarize(
        transactions,
        range: range,
        category: 'GAJI',
      );
      expect(result.summary.count, 1);
      expect(result.summary.income, 100000);
      expect(result.summary.expense, 0);
    });

    test('data kosong menghasilkan nol — bukan angka palsu lain', () {
      final result = filterAndSummarize(const []);
      expect(result.summary.income, 0);
      expect(result.summary.expense, 0);
      expect(result.summary.net, 0);
      expect(result.summary.count, 0);
      expect(result.transactions, isEmpty);
    });
  });

  group('growthRate — aman terhadap nol', () {
    test('periode sebelumnya nol → null (tidak dibagi nol)', () {
      expect(growthRate(current: 100, previous: 0), isNull);
    });

    test('hitung persentase perubahan yang benar', () {
      expect(growthRate(current: 120, previous: 100), closeTo(0.2, 1e-9));
      expect(growthRate(current: 80, previous: 100), closeTo(-0.2, 1e-9));
      expect(growthRate(current: 0, previous: 50), closeTo(-1, 1e-9));
    });
  });

  group('buildTrendBuckets — tren waktu untuk grafik', () {
    test('rentang pendek memakai bucket harian sejumlah hari berlalu', () {
      final now = DateTime(2026, 12, 6, 10);
      final range = resolvePeriodRange(PeriodFilter.last7Days, now: now);
      final transactions = [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 50000,
          category: 'Gaji',
          date: DateTime(2026, 12, 6, 9),
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 10000,
          category: 'Makan',
          date: DateTime(2026, 12, 1, 12),
        ),
      ];
      final buckets = buildTrendBuckets(transactions, range, now: now);

      expect(buckets.length, 7); // 30 Nov … 6 Des (hari ini)
      expect(buckets.last.label, '6');
      expect(buckets.last.income, 50000);
      expect(buckets.first.label, '30');
      expect(buckets.first.income, 0);
      final dayOne = buckets.firstWhere((b) => b.label == '1');
      expect(dayOne.expense, 10000);
    });

    test('rentang panjang memakai bucket bulanan (maksimal 12)', () {
      final now = DateTime(2026, 12, 6);
      final range = resolvePeriodRange(PeriodFilter.allTime, now: now);
      final transactions = [
        _tx(
          uuid: 'i1',
          type: TransactionType.income,
          amount: 70000,
          category: 'Gaji',
          date: DateTime(2026, 11, 10),
        ),
        _tx(
          uuid: 'i2',
          type: TransactionType.income,
          amount: 30000,
          category: 'Bonus',
          date: DateTime(2026, 12, 2),
        ),
        _tx(
          uuid: 'e1',
          type: TransactionType.expense,
          amount: 5000,
          category: 'Makan',
          date: DateTime(2020, 6, 1),
        ),
      ];
      final buckets = buildTrendBuckets(transactions, range, now: now);

      expect(buckets.length, lessThanOrEqualTo(12));
      expect(buckets.last.label, 'Des');
      expect(buckets.last.income, 30000);
      expect(buckets[buckets.length - 2].label, 'Nov');
      expect(buckets[buckets.length - 2].income, 70000);
      // Data historis (2020) tetap tampil sebagai bucket sendiri.
      expect(buckets.first.label, 'Jun');
      expect(buckets.first.expense, 5000);
    });

    test('hanya transaksi income/expense yang masuk bucket', () {
      final now = DateTime(2026, 12, 6);
      final range = resolvePeriodRange(PeriodFilter.today, now: now);
      final buckets = buildTrendBuckets(
        [
          _tx(
            uuid: 'i1',
            type: TransactionType.income,
            amount: 10000,
            category: 'Gaji',
            date: DateTime(2026, 12, 6, 9),
          ),
        ],
        range,
        now: now,
      );
      expect(buckets.single.income, 10000);
      expect(buckets.single.expense, 0);
    });
  });

  group('summarizeDebts — jumlah catatan belum lunas (M5)', () {
    test('menghitung sisa + jumlah belum lunas setelah pembayaran', () {
      final records = [
        _record(uuid: 'd1', type: DebtType.debt, initialAmount: 100000),
        _record(uuid: 'd2', type: DebtType.debt, initialAmount: 50000),
        _record(uuid: 'r1', type: DebtType.receivable, initialAmount: 80000),
        _record(
          uuid: 'r2',
          type: DebtType.receivable,
          initialAmount: 20000,
          isArchived: true,
        ),
      ];
      final totals = buildPaidTotals([
        _payment(uuid: 'p1', debtRecordUuid: 'd1', amount: 40000),
        _payment(uuid: 'p2', debtRecordUuid: 'r1', amount: 80000), // lunas
      ]);

      final summary = summarizeDebts(records, totals);
      // Sisa setelah pembayaran valid — bukan nominal awal.
      expect(summary.totalDebtRemaining, 110000); // (100k−40k) + 50k
      expect(summary.totalReceivableRemaining, 0); // r1 lunas, r2 arsip
      expect(summary.unpaidDebtCount, 2);
      expect(summary.unpaidReceivableCount, 0);
      expect(summary.unpaidCount, 2);
      expect(summary.activeCount, 3);
      expect(summary.totalRemaining, 110000);
    });

    test('tanpa pembayaran semua catatan aktif belum lunas', () {
      final summary = summarizeDebts([
        _record(uuid: 'd1', type: DebtType.debt, initialAmount: 10000),
        _record(uuid: 'r1', type: DebtType.receivable, initialAmount: 20000),
      ]);
      expect(summary.unpaidDebtCount, 1);
      expect(summary.unpaidReceivableCount, 1);
      expect(summary.totalDebtRemaining, 10000);
      expect(summary.totalReceivableRemaining, 20000);
    });
  });
}
