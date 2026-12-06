import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/utils/period_filter.dart';
import '../../../../core/widgets/period_filter_bar.dart';
import '../../../debt/presentation/pages/debt_list_page.dart';
import '../../../debt/presentation/providers/debt_list_provider.dart';
import '../../../debt/presentation/providers/debt_payment_list_provider.dart';
import '../../../debt/presentation/widgets/debt_summary_card.dart';
import '../../../transaction/data/models/transaction_model.dart';
import '../../../transaction/domain/transaction_summary.dart';
import '../../../transaction/presentation/providers/period_filter_provider.dart';
import '../../../transaction/presentation/providers/transaction_list_provider.dart';

class InsightPage extends ConsumerWidget {
  const InsightPage({super.key});

  static final _currency = NumberFormat.decimalPattern('id_ID');

  List<_Tip> _buildTips({
    required double income,
    required double expense,
    required double? expenseRatio,
    required List<MapEntry<String, double>> topExpense,
    required double? expenseTrend,
    required int transactionCount,
  }) {
    final tips = <_Tip>[];
    if (income <= 0 && expense <= 0) return tips;

    if (income <= 0 && expense > 0) {
      tips.add(
        _Tip(
          Icons.account_balance_wallet_outlined,
          'Belum ada pemasukan tercatat di periode ini. Pengeluaran '
          'Rp${_currency.format(expense)} sepenuhnya memakai saldo lama.',
        ),
      );
    } else if (expense > income) {
      tips.add(
        _Tip(
          Icons.warning_amber_rounded,
          'Pengeluaran melebihi pemasukan '
          'Rp${_currency.format(expense - income)}. Tunda belanja '
          'non-esensial dan prioritaskan kebutuhan.',
        ),
      );
    } else if (expenseRatio != null) {
      final pct = expenseRatio * 100;
      if (pct >= 80) {
        tips.add(
          _Tip(
            Icons.speed_rounded,
            'Hampir seluruh pemasukan terpakai (${pct.toStringAsFixed(0)}%). '
            'Sisakan dana untuk kebutuhan mendadak.',
          ),
        );
      } else if (pct >= 50) {
        tips.add(
          _Tip(
            Icons.balance_rounded,
            'Pengeluaranmu ${pct.toStringAsFixed(0)}% dari pemasukan. '
            'Masih ada sisa — pertahankan pola ini.',
          ),
        );
      } else {
        tips.add(
          _Tip(
            Icons.thumb_up_alt_outlined,
            'Bagus! Hanya ${pct.toStringAsFixed(0)}% pemasukan yang terpakai. '
            'Sisa dana bisa dialokasikan untuk tujuan lain.',
          ),
        );
      }
    }

    if (topExpense.isNotEmpty && expense > 0) {
      final share = topExpense.first.value / expense;
      if (share >= 0.4) {
        tips.add(
          _Tip(
            Icons.pie_chart_outline_rounded,
            'Kategori "${topExpense.first.key}" menyerap '
            '${(share * 100).toStringAsFixed(0)}% pengeluaran. '
            'Coba tetapkan batas per transaksi.',
          ),
        );
      }
      if (topExpense.length >= 3) {
        final top3 = topExpense
            .take(3)
            .fold<double>(0, (total, e) => total + e.value);
        final top3Share = top3 / expense;
        if (top3Share >= 0.7) {
          tips.add(
            _Tip(
              Icons.filter_alt_outlined,
              '3 kategori teratas menghabiskan '
              '${(top3Share * 100).toStringAsFixed(0)}% pengeluaran. '
              'Fokus evaluasi ke sana.',
            ),
          );
        }
      }
    }

    if (expenseTrend != null) {
      if (expenseTrend > 0.2) {
        tips.add(
          _Tip(
            Icons.trending_up_rounded,
            'Pengeluaran naik ${(expenseTrend * 100).toStringAsFixed(0)}% '
            'dibanding periode sebelumnya. Cek transaksi terbesar pada '
            'periode ini.',
          ),
        );
      } else if (expenseTrend < -0.2) {
        tips.add(
          _Tip(
            Icons.trending_down_rounded,
            'Pengeluaran turun ${(-expenseTrend * 100).toStringAsFixed(0)}% '
            'dibanding periode sebelumnya. Pola hemat yang bagus!',
          ),
        );
      }
    }

    if (transactionCount >= 5) {
      tips.add(
        const _Tip(
          Icons.edit_note_rounded,
          'Konsisten mencatat! Semakin lengkap datanya, analisa makin akurat.',
        ),
      );
    }

    if (tips.isEmpty) {
      tips.add(
        const _Tip(
          Icons.lightbulb_outline,
          'Catatan keuanganmu stabil. Lanjutkan mencatat rutin agar analisa '
          'makin tajam.',
        ),
      );
    }
    return tips.take(4).toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txAsync = ref.watch(transactionListProvider);
    final period = ref.watch(periodFilterProvider);
    final periodRange = resolvePeriodRange(period);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Analisa'),
            Text(
              'Ringkasan otomatis dari datamu',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: txAsync.when(
        data: (tx) {
          if (tx.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.insights_outlined,
                      size: 64,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Belum ada data untuk dianalisa',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Catat beberapa transaksi dulu, lalu kembali ke sini.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          // Satu filter periode yang sama dengan Dashboard; income/expense
          // hanya dari TransactionModel — transfer, utang/piutang, dan
          // pembayaran tidak pernah masuk (ADR-017).
          final periodData = filterAndSummarize(tx, range: periodRange);
          final filtered = periodData.transactions;
          final summary = periodData.summary;
          final income = summary.income;
          final expense = summary.expense;
          final balance = summary.net;
          final expenseRatio = income > 0 ? expense / income : null;

          if (filtered.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_busy_rounded,
                      size: 64,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Tidak ada transaksi pada periode ini',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Periode "${period.label}" belum memiliki data. '
                      'Pilih periode lain untuk melihat analisa.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () =>
                          ref.read(periodFilterProvider.notifier).state =
                              PeriodFilter.allTime,
                      child: const Text('Tampilkan semua waktu'),
                    ),
                  ],
                ),
              ),
            );
          }

          final byCatExpense = <String, double>{};
          final byCatIncome = <String, double>{};
          TransactionModel? biggest;
          for (final e in filtered) {
            if (e.type == TransactionType.expense) {
              byCatExpense.update(
                e.category,
                (v) => v + e.amount,
                ifAbsent: () => e.amount,
              );
              if (biggest == null || e.amount > biggest.amount) biggest = e;
            } else {
              byCatIncome.update(
                e.category,
                (v) => v + e.amount,
                ifAbsent: () => e.amount,
              );
            }
          }
          List<MapEntry<String, double>> topOf(Map<String, double> source) =>
              (source.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value)))
                  .take(5)
                  .toList();
          final topExpense = topOf(byCatExpense);
          final topIncome = topOf(byCatIncome);

          // Rata-rata: harian untuk periode berbatas, bulanan untuk
          // "Semua waktu" — penyebut tidak pernah nol.
          final now = DateTime.now();
          final bool useDailyBasis = period != PeriodFilter.allTime;
          final double divisor;
          final String unitLabel;
          if (useDailyBasis) {
            divisor = periodRange.elapsedDayCount(now).toDouble();
            unitLabel = 'harian';
          } else {
            final months = tx
                .map((e) => DateTime(e.date.year, e.date.month))
                .toSet()
                .length;
            divisor = months > 0 ? months.toDouble() : 1;
            unitLabel = 'bulanan';
          }
          final avgIncome = income / divisor;
          final avgExpense = expense / divisor;

          // Tren vs periode sebelumnya (null untuk "Semua waktu").
          final previousRange = resolvePreviousRange(period, now: now);
          double? incomeTrend;
          double? expenseTrend;
          if (previousRange != null) {
            final previous = filterAndSummarize(
              tx,
              range: previousRange,
            ).summary;
            incomeTrend = growthRate(
              current: income,
              previous: previous.income,
            );
            expenseTrend = growthRate(
              current: expense,
              previous: previous.expense,
            );
          }
          final buckets = buildTrendBuckets(tx, periodRange, now: now);

          final tips = _buildTips(
            income: income,
            expense: expense,
            expenseRatio: expenseRatio,
            topExpense: topExpense,
            expenseTrend: expenseTrend,
            transactionCount: filtered.length,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
            children: [
              PeriodFilterBar(
                selected: period,
                onSelected: (value) =>
                    ref.read(periodFilterProvider.notifier).state = value,
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _ExpenseRatioCard(
                  income: income,
                  expense: expense,
                  ratio: expenseRatio,
                  balance: balance,
                  currency: _currency,
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        label: 'Pemasukan',
                        value: 'Rp${_currency.format(income)}',
                        icon: Icons.arrow_downward,
                        color: Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MiniStat(
                        label: 'Pengeluaran',
                        value: 'Rp${_currency.format(expense)}',
                        icon: Icons.arrow_upward,
                        color: Colors.red.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _MiniStat(
                  label: 'Selisih pemasukan − pengeluaran',
                  value:
                      '${balance >= 0 ? '+' : '-'} '
                      'Rp${_currency.format(balance.abs())}',
                  icon: Icons.swap_vert_rounded,
                  color: balance >= 0
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        label: 'Rata-rata pemasukan $unitLabel',
                        value: 'Rp${_currency.format(avgIncome)}',
                        icon: Icons.arrow_downward,
                        color: Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MiniStat(
                        label: 'Rata-rata pengeluaran $unitLabel',
                        value: 'Rp${_currency.format(avgExpense)}',
                        icon: Icons.arrow_upward,
                        color: Colors.red.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              if (biggest != null) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _MiniStat(
                    label: 'Pengeluaran terbesar',
                    value:
                        'Rp${_currency.format(biggest.amount)} • '
                        '${biggest.category}',
                    icon: Icons.flag_outlined,
                    color: Colors.orange.shade800,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Tren',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (previousRange != null) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _TrendCompareCard(
                    incomeTrend: incomeTrend,
                    expenseTrend: expenseTrend,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _TrendChart(buckets: buckets),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Kategori pengeluaran teratas',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: topExpense.isEmpty
                    ? Text(
                        'Belum ada pengeluaran pada periode ini.',
                        style: theme.textTheme.bodySmall,
                      )
                    : Column(
                        children: [
                          for (final entry in topExpense)
                            _CategoryBar(
                              category: entry.key,
                              amount: entry.value,
                              share: expense > 0 ? entry.value / expense : 0,
                              currency: _currency,
                            ),
                        ],
                      ),
              ),
              if (topIncome.isNotEmpty) ...[
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Kategori pemasukan teratas',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      for (final entry in topIncome)
                        _CategoryBar(
                          category: entry.key,
                          amount: entry.value,
                          share: income > 0 ? entry.value / income : 0,
                          currency: _currency,
                          color: Colors.green.shade700,
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 4),
              DebtSummaryCard(
                currencyFormat: _currency,
                onOpen: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DebtListPage()),
                ),
                onRetry: () {
                  ref.invalidate(debtListProvider);
                  ref.invalidate(debtPaymentListProvider);
                },
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Saran & insight',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: tips.isEmpty
                    ? Text(
                        'Belum ada data pada periode ini.',
                        style: theme.textTheme.bodySmall,
                      )
                    : Column(
                        children: [for (final tip in tips) _TipCard(tip: tip)],
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Gagal memuat data: $e', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(transactionListProvider),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tip {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;
}

class _ExpenseRatioCard extends StatelessWidget {
  const _ExpenseRatioCard({
    required this.income,
    required this.expense,
    required this.ratio,
    required this.balance,
    required this.currency,
  });

  final double income;
  final double expense;
  final double? ratio;
  final double balance;
  final NumberFormat currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = ratio == null ? null : ratio! * 100;
    final label = ratio == null
        ? 'Belum ada pemasukan'
        : ratio! <= 0.5
        ? 'Sehat'
        : ratio! <= 0.8
        ? 'Cukup'
        : 'Perlu perhatian';
    final value = percent == null ? '—' : '${percent.toStringAsFixed(0)}%';
    final progress = ratio == null ? 0.0 : ratio!.clamp(0.0, 1.0);
    final bottomText = balance >= 0
        ? 'Sisa dana Rp${currency.format(balance)}'
        : 'Defisit Rp${currency.format(balance.abs())}';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.colorScheme.primary, theme.colorScheme.tertiary],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rasio pengeluaran',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    Text(
                      'Seberapa besar pemasukan yang terpakai',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            bottomText,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          if (ratio != null && ratio! > 1) ...[
            const SizedBox(height: 4),
            Text(
              'Pengeluaran lebih besar Rp${currency.format(expense - income)} '
              'dari pemasukan.',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Perbandingan pemasukan/pengeluaran terhadap periode sebelumnya.
class _TrendCompareCard extends StatelessWidget {
  const _TrendCompareCard({
    required this.incomeTrend,
    required this.expenseTrend,
  });

  final double? incomeTrend;
  final double? expenseTrend;

  Widget _row(BuildContext context, String label, double? trend, Color color) {
    final theme = Theme.of(context);
    final String chip;
    if (trend == null) {
      chip = '—';
    } else {
      final pct = (trend * 100).toStringAsFixed(0);
      chip = trend >= 0 ? '↑ $pct%' : '↓ ${(-trend * 100).toStringAsFixed(0)}%';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            trend == null
                ? Icons.remove_rounded
                : trend >= 0
                ? Icons.trending_up_rounded
                : Icons.trending_down_rounded,
            size: 16,
            color: trend == null ? theme.colorScheme.outline : color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (trend == null ? theme.colorScheme.outlineVariant : color)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              chip,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: trend == null
                    ? theme.colorScheme.onSurfaceVariant
                    : color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dibanding periode sebelumnya',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          _row(context, 'Pemasukan', incomeTrend, Colors.green.shade700),
          _row(context, 'Pengeluaran', expenseTrend, Colors.red.shade700),
        ],
      ),
    );
  }
}

/// Grafik batang sederhana (tanpa library baru): dua batang per bucket —
/// pemasukan (hijau) dan pengeluaran (merah).
class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.buckets});

  final List<TrendBucket> buckets;

  static const _chartHeight = 96.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var max = 0.0;
    for (final bucket in buckets) {
      if (bucket.income > max) max = bucket.income;
      if (bucket.expense > max) max = bucket.expense;
    }
    if (max <= 0) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Text(
          'Belum ada pemasukan/pengeluaran pada periode ini.',
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    double heightOf(double value) {
      if (value <= 0) return 0;
      final h = (value / max) * _chartHeight;
      return h < 2 ? 2 : h;
    }

    final showEveryLabel = buckets.length <= 16;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LegendDot(color: Colors.green.shade700, label: 'Masuk'),
              const SizedBox(width: 14),
              _LegendDot(color: Colors.red.shade700, label: 'Keluar'),
              const Spacer(),
              Text(
                '${buckets.length} bucket',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: _chartHeight + 20,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < buckets.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                width: 5,
                                height: heightOf(buckets[i].income),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade700,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Container(
                                width: 5,
                                height: heightOf(buckets[i].expense),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade700,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (showEveryLabel || i.isEven)
                                ? buckets[i].label
                                : '',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 9,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.category,
    required this.amount,
    required this.share,
    required this.currency,
    this.color,
  });

  final String category;
  final double amount;
  final double share;
  final NumberFormat currency;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final barColor = color ?? theme.colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                'Rp${currency.format(amount)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: share.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard({required this.tip});

  final _Tip tip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(tip.icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tip.text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
