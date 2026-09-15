import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../transaction/data/models/transaction_model.dart';
import '../../../transaction/presentation/providers/transaction_list_provider.dart';

class InsightPage extends ConsumerWidget {
  const InsightPage({super.key});

  static final _currency = NumberFormat.decimalPattern('id_ID');

  static double _sum(Iterable<TransactionModel> list, TransactionType type) {
    return list
        .where((e) => e.type == type)
        .fold<double>(0, (total, e) => total + e.amount);
  }

  List<String> _buildTips({
    required double income,
    required double expense,
    required double rate,
    required List<MapEntry<String, double>> topExpense,
    required double? trend,
  }) {
    final tips = <String>[];
    if (income <= 0 && expense <= 0) return tips;
    if (expense > income) {
      tips.add(
        'Pengeluaran bulan ini melebihi pemasukan. Coba potong 1 kategori terbesar dulu.',
      );
    } else if (rate >= 0.2) {
      tips.add(
        'Keren! Kamu menyisihkan ${(rate * 100).toStringAsFixed(0)}% pemasukan bulan ini. Pertahankan.',
      );
    } else if (rate >= 0) {
      tips.add(
        'Kamu masih surplus, tapi di bawah 20%. Naikkan sedikit tabungan tiap minggu.',
      );
    }
    if (topExpense.isNotEmpty && expense > 0) {
      final share = topExpense.first.value / expense;
      if (share >= 0.4) {
        tips.add(
          'Kategori "${topExpense.first.key}" memakan ${(share * 100).toStringAsFixed(0)}% pengeluaran. Batasi anggarannya minggu depan.',
        );
      }
    }
    if (trend != null) {
      if (trend > 0.2) {
        tips.add(
          'Pengeluaran naik ${(trend * 100).toStringAsFixed(0)}% dibanding bulan lalu. Cek transaksi terbesar bulan ini.',
        );
      } else if (trend < -0.2) {
        tips.add(
          'Pengeluaran turun ${(-trend * 100).toStringAsFixed(0)}% dibanding bulan lalu. Pola hemat yang bagus!',
        );
      }
    }
    if (tips.isEmpty) {
      tips.add('Keuanganmu stabil. Catat rutin tiap hari biar analisanya makin akurat.');
    }
    return tips;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txAsync = ref.watch(transactionListProvider);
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

          final now = DateTime.now();
          final startThis = DateTime(now.year, now.month);
          final startLast = DateTime(now.year, now.month - 1);
          final thisMonth =
              tx.where((e) => !e.date.isBefore(startThis)).toList();
          final lastMonth = tx
              .where((e) =>
                  !e.date.isBefore(startLast) && e.date.isBefore(startThis))
              .toList();

          final income = _sum(thisMonth, TransactionType.income);
          final expense = _sum(thisMonth, TransactionType.expense);
          final balance = income - expense;
          final rate = income > 0 ? (balance / income).clamp(-1.0, 1.0) : 0.0;

          final byCat = <String, double>{};
          for (final e in thisMonth) {
            if (e.type != TransactionType.expense) continue;
            byCat.update(e.category, (v) => v + e.amount,
                ifAbsent: () => e.amount);
          }
          final topExpense = (byCat.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value)))
              .take(5)
              .toList();

          TransactionModel? biggest;
          for (final e in thisMonth) {
            if (e.type != TransactionType.expense) continue;
            if (biggest == null || e.amount > biggest.amount) biggest = e;
          }

          final avgDaily = expense / now.day;
          final lastExpense = _sum(lastMonth, TransactionType.expense);
          final double? trend = lastExpense > 0
              ? (expense - lastExpense) / lastExpense
              : null;

          final tips = _buildTips(
            income: income,
            expense: expense,
            rate: rate.toDouble(),
            topExpense: topExpense,
            trend: trend,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _HealthCard(
                rate: rate.toDouble(),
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
                label: 'Rata-rata belanja harian',
                value: 'Rp${_currency.format(avgDaily)}',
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
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (topExpense.isEmpty)
                Text(
                  'Belum ada pengeluaran bulan ini.',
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
                'Saran untukmu',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              for (final tip in tips) _TipCard(text: tip),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({
    required this.rate,
    required this.balance,
    required this.currency,
  });

  final double rate;
  final double balance;
  final NumberFormat currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = (rate * 100).toStringAsFixed(0);
    final label = rate >= 0.2
        ? 'Sehat'
        : rate >= 0
            ? 'Cukup'
            : 'Perlu perhatian';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primary,
            theme.colorScheme.tertiary,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Rasio tabungan bulan ini',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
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
            '$pct%',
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
              value: rate.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withOpacity(0.25),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Selisih Rp${currency.format(balance)}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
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
          color: theme.colorScheme.outlineVariant.withOpacity(0.4),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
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
          color: theme.colorScheme.outlineVariant.withOpacity(0.4),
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
              backgroundColor:
                  theme.colorScheme.surfaceContainerHighest,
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
  const _TipCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withOpacity(0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lightbulb_outline,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
