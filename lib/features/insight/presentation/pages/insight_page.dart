import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../transaction/data/models/transaction_model.dart';
import '../../../transaction/presentation/providers/transaction_list_provider.dart';
import '../providers/insight_month_filter_provider.dart';

class InsightPage extends ConsumerWidget {
  const InsightPage({super.key});

  static final _currency = NumberFormat.decimalPattern('id_ID');

  static double _sum(Iterable<TransactionModel> list, TransactionType type) {
    return list
        .where((e) => e.type == type)
        .fold<double>(0, (total, e) => total + e.amount);
  }

  List<_Tip> _buildTips({
    required double income,
    required double expense,
    required double? expenseRatio,
    required List<MapEntry<String, double>> topExpense,
    required double? trend,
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

    if (trend != null) {
      if (trend > 0.2) {
        tips.add(
          _Tip(
            Icons.trending_up_rounded,
            'Pengeluaran naik ${(trend * 100).toStringAsFixed(0)}% '
            'dibanding bulan sebelumnya. Cek transaksi terbesar pada periode ini.',
          ),
        );
      } else if (trend < -0.2) {
        tips.add(
          _Tip(
            Icons.trending_down_rounded,
            'Pengeluaran turun ${(-trend * 100).toStringAsFixed(0)}% '
            'dibanding bulan sebelumnya. Pola hemat yang bagus!',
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
    final selectedMonth = ref.watch(insightMonthFilterProvider);
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;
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

          final months = tx
              .map((e) => DateTime(e.date.year, e.date.month))
              .toSet();
          if (selectedMonth != null) {
            months.add(DateTime(selectedMonth.year, selectedMonth.month));
          }
          final monthList = months.toList()..sort((a, b) => b.compareTo(a));

          final filtered = selectedMonth == null
              ? tx
              : tx
                    .where(
                      (e) =>
                          e.date.year == selectedMonth.year &&
                          e.date.month == selectedMonth.month,
                    )
                    .toList();

          final income = _sum(filtered, TransactionType.income);
          final expense = _sum(filtered, TransactionType.expense);
          final balance = income - expense;
          final expenseRatio = income > 0 ? expense / income : null;

          final byCat = <String, double>{};
          for (final e in filtered) {
            if (e.type != TransactionType.expense) continue;
            byCat.update(
              e.category,
              (v) => v + e.amount,
              ifAbsent: () => e.amount,
            );
          }
          final topExpense =
              (byCat.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value)))
                  .take(5)
                  .toList();

          TransactionModel? biggest;
          for (final e in filtered) {
            if (e.type != TransactionType.expense) continue;
            if (biggest == null || e.amount > biggest.amount) biggest = e;
          }

          final now = DateTime.now();
          final String averageLabel;
          final double averageValue;
          if (selectedMonth != null) {
            final isCurrentMonth =
                selectedMonth.year == now.year &&
                selectedMonth.month == now.month;
            final days = isCurrentMonth
                ? now.day
                : DateTime(selectedMonth.year, selectedMonth.month + 1, 0).day;
            averageLabel = 'Rata-rata belanja harian';
            averageValue = days > 0 ? expense / days : 0;
          } else {
            final monthsWithData = months.length;
            averageLabel = 'Rata-rata belanja bulanan';
            averageValue = monthsWithData > 0 ? expense / monthsWithData : 0;
          }

          double? trend;
          if (selectedMonth != null) {
            final prevStart = DateTime(
              selectedMonth.year,
              selectedMonth.month - 1,
            );
            final prevExpense = _sum(
              tx.where(
                (e) =>
                    e.date.year == prevStart.year &&
                    e.date.month == prevStart.month,
              ),
              TransactionType.expense,
            );
            if (prevExpense > 0) {
              trend = (expense - prevExpense) / prevExpense;
            }
          }

          final tips = _buildTips(
            income: income,
            expense: expense,
            expenseRatio: expenseRatio,
            topExpense: topExpense,
            trend: trend,
            transactionCount: filtered.length,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _MonthFilterBar(
                months: monthList,
                selected: selectedMonth,
                localeReady: localeReady,
                onSelected: (value) =>
                    ref.read(insightMonthFilterProvider.notifier).state = value,
              ),
              const SizedBox(height: 12),
              _ExpenseRatioCard(
                income: income,
                expense: expense,
                ratio: expenseRatio,
                balance: balance,
                currency: _currency,
              ),
              const SizedBox(height: 12),
              Row(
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
              const SizedBox(height: 12),
              _MiniStat(
                label: averageLabel,
                value: 'Rp${_currency.format(averageValue)}',
                icon: Icons.calendar_today_outlined,
                color: theme.colorScheme.primary,
              ),
              if (biggest != null) ...[
                const SizedBox(height: 12),
                _MiniStat(
                  label: 'Pengeluaran terbesar',
                  value:
                      'Rp${_currency.format(biggest.amount)} • ${biggest.category}',
                  icon: Icons.flag_outlined,
                  color: Colors.orange.shade800,
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'Kategori teratas',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (topExpense.isEmpty)
                Text(
                  'Belum ada pengeluaran pada periode ini.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final entry in topExpense)
                  _CategoryBar(
                    category: entry.key,
                    amount: entry.value,
                    share: expense > 0 ? entry.value / expense : 0,
                    currency: _currency,
                  ),
              const SizedBox(height: 20),
              Text(
                'Saran & insight',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (tips.isEmpty)
                Text(
                  'Belum ada data pada periode ini.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final tip in tips) _TipCard(tip: tip),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}

class _Tip {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;
}

class _MonthFilterBar extends StatelessWidget {
  const _MonthFilterBar({
    required this.months,
    required this.selected,
    required this.localeReady,
    required this.onSelected,
  });

  final List<DateTime> months;
  final DateTime? selected;
  final bool localeReady;
  final ValueChanged<DateTime?> onSelected;

  String _label(DateTime month) {
    if (localeReady) {
      return DateFormat('MMM yyyy', 'id_ID').format(month);
    }
    const names = [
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
    return '${names[month.month - 1]} ${month.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: months.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            final active = selected == null;
            return FilterChip(
              label: const Text('Semua bulan'),
              avatar: Icon(
                Icons.calendar_month_rounded,
                size: 16,
                color: active
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.primary,
              ),
              selected: active,
              showCheckmark: false,
              onSelected: (_) => onSelected(null),
              selectedColor: theme.colorScheme.primary,
              labelStyle: TextStyle(
                color: active
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            );
          }
          final month = months[index - 1];
          final active =
              selected != null &&
              selected!.year == month.year &&
              selected!.month == month.month;
          return FilterChip(
            label: Text(_label(month)),
            avatar: Icon(
              Icons.event_rounded,
              size: 16,
              color: active
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.primary,
            ),
            selected: active,
            showCheckmark: false,
            onSelected: (_) => onSelected(active ? null : month),
            selectedColor: theme.colorScheme.primary,
            labelStyle: TextStyle(
              color: active
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          );
        },
      ),
    );
  }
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.category,
    required this.amount,
    required this.share,
    required this.currency,
  });

  final String category;
  final double amount;
  final double share;
  final NumberFormat currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              valueColor: AlwaysStoppedAnimation<Color>(
                theme.colorScheme.primary,
              ),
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
