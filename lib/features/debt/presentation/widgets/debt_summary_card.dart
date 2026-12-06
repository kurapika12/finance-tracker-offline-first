import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/preferences/balance_visibility_provider.dart';
import '../providers/debt_summary_provider.dart';

/// Kartu ringkasan utang/piutang untuk Dashboard & Analisa.
///
/// Menampilkan **sisa** kewajiban (nominal awal − seluruh pembayaran
/// valid) beserta jumlah catatan yang belum lunas — bukan nominal awal.
/// Memakai [debtSummaryProvider] sehingga angkanya selalu sama dengan
/// halaman Utang & Piutang.
class DebtSummaryCard extends ConsumerWidget {
  const DebtSummaryCard({
    super.key,
    required this.currencyFormat,
    this.onOpen,
    this.onRetry,
  });

  final NumberFormat currencyFormat;

  /// Dibuka saat kartu diketuk (menuju halaman Utang & Piutang).
  final VoidCallback? onOpen;

  /// Dipanggil saat ringkasan gagal dimuat (mis. invalidate provider).
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final summaryAsync = ref.watch(debtSummaryProvider);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: summaryAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(20),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ringkasan utang/piutang gagal dimuat.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  child: const Text(
                    'Coba lagi',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        data: (summary) {
          String amount(double value) =>
              isVisible ? 'Rp${currencyFormat.format(value)}' : 'Rp ******';
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.handshake_outlined,
                        size: 16,
                        color: theme.colorScheme.tertiary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Utang & piutang berjalan',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      if (onOpen != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: theme.colorScheme.outline,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _DebtAmount(
                          label: 'Sisa utang dibayar',
                          value: amount(summary.totalDebtRemaining),
                          count: summary.unpaidDebtCount,
                          color: Colors.orange.shade800,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 44,
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      Expanded(
                        child: _DebtAmount(
                          label: 'Sisa piutang diterima',
                          value: amount(summary.totalReceivableRemaining),
                          count: summary.unpaidReceivableCount,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DebtAmount extends StatelessWidget {
  const _DebtAmount({
    required this.label,
    required this.value,
    required this.count,
    required this.color,
  });

  final String label;
  final String value;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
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
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          '$count catatan belum lunas',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
