import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/preferences/balance_visibility_provider.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../wallet/presentation/providers/wallet_list_provider.dart';
import '../../data/models/debt_record_model.dart';
import '../../domain/debt_status.dart';
import '../providers/debt_list_provider.dart';
import '../providers/debt_payment_list_provider.dart';
import 'debt_detail_page.dart';
import 'debt_form_page.dart';

/// Halaman Utang & Piutang: dua tab, ringkasan sisa, daftar per jenis,
/// dan arsip yang tetap menjaga histori.
class DebtListPage extends ConsumerStatefulWidget {
  const DebtListPage({super.key});

  @override
  ConsumerState<DebtListPage> createState() => _DebtListPageState();
}

class _DebtListPageState extends ConsumerState<DebtListPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _showArchived = false;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showToast(String message, {bool isError = false}) {
    showAppToast(
      context,
      message,
      icon: isError
          ? Icons.error_outline_rounded
          : Icons.check_circle_outline_rounded,
      accent: isError ? Colors.red.shade400 : Colors.green.shade400,
      duration: const Duration(milliseconds: 1500),
    );
  }

  Future<void> _openForm({DebtRecord? existing, DebtType? type}) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DebtFormPage(
          type: existing?.type ?? type ?? DebtType.debt,
          existing: existing,
        ),
      ),
    );
    if (result == true && mounted) {
      _showToast(existing != null ? 'Catatan diperbarui' : 'Catatan tersimpan');
    }
  }

  Future<void> _openDetail(DebtRecord record) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DebtDetailPage(record: record)),
    );
  }

  DebtType get _currentType =>
      _tabController.index == 0 ? DebtType.debt : DebtType.receivable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final debtsAsync = ref.watch(debtListProvider);
    final paymentsAsync = ref.watch(debtPaymentListProvider);
    final walletsAsync = ref.watch(walletListProvider);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;

    final walletNames = <String, String>{};
    for (final wallet in walletsAsync.valueOrNull ?? const []) {
      walletNames[wallet.uuid] = wallet.name;
    }

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Utang & Piutang'),
            Text(
              'Pinjam-meminjam uang langsung',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _showArchived ? 'Kembali ke aktif' : 'Lihat arsip',
            onPressed: () => setState(() => _showArchived = !_showArchived),
            icon: Icon(
              _showArchived
                  ? Icons.unarchive_outlined
                  : Icons.inventory_2_outlined,
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Utang'),
            Tab(text: 'Piutang'),
          ],
        ),
      ),
      body: debtsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(debtListProvider),
        ),
        data: (records) {
          if (paymentsAsync.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (paymentsAsync.hasError) {
            return _ErrorState(
              message: '${paymentsAsync.error}',
              onRetry: () => ref.invalidate(debtPaymentListProvider),
            );
          }
          final paidTotals = buildPaidTotals(paymentsAsync.requireValue);
          final summary = summarizeDebts(records, paidTotals);
          return Column(
            children: [
              _SummaryCard(
                summary: summary,
                isVisible: isVisible,
                currencyFormat: _currencyFormat,
                showArchived: _showArchived,
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _DebtListView(
                      type: DebtType.debt,
                      records: records,
                      showArchived: _showArchived,
                      walletNames: walletNames,
                      paidTotals: paidTotals,
                      isVisible: isVisible,
                      currencyFormat: _currencyFormat,
                      localeReady: localeReady,
                      onCreate: () => _openForm(type: DebtType.debt),
                      onOpen: _openDetail,
                    ),
                    _DebtListView(
                      type: DebtType.receivable,
                      records: records,
                      showArchived: _showArchived,
                      walletNames: walletNames,
                      paidTotals: paidTotals,
                      isVisible: isVisible,
                      currencyFormat: _currencyFormat,
                      localeReady: localeReady,
                      onCreate: () => _openForm(type: DebtType.receivable),
                      onOpen: _openDetail,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: _showArchived
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openForm(type: _currentType),
              icon: const Icon(Icons.handshake_outlined),
              label: Text(_currentType == DebtType.debt ? 'Utang' : 'Piutang'),
            ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.isVisible,
    required this.currencyFormat,
    required this.showArchived,
  });

  final DebtSummary summary;
  final bool isVisible;
  final NumberFormat currencyFormat;
  final bool showArchived;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hidden = !isVisible;
    String amount(double value) =>
        hidden ? 'Rp ******' : 'Rp${currencyFormat.format(value)}';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(16),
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
      child: Row(
        children: [
          Expanded(
            child: _SummaryTile(
              label: 'Sisa utang',
              value: amount(summary.totalDebtRemaining),
              color: Colors.orange.shade800,
              icon: Icons.arrow_downward_rounded,
            ),
          ),
          Container(
            width: 1,
            height: 48,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          Expanded(
            child: _SummaryTile(
              label: 'Sisa piutang',
              value: amount(summary.totalReceivableRemaining),
              color: theme.colorScheme.primary,
              icon: Icons.arrow_upward_rounded,
            ),
          ),
          Container(
            width: 1,
            height: 48,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          Expanded(
            child: _SummaryTile(
              label: showArchived ? 'Diarsipkan' : 'Catatan aktif',
              value: showArchived ? '—' : '${summary.activeCount}',
              color: theme.colorScheme.tertiary,
              icon: Icons.receipt_long_rounded,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _DebtListView extends StatelessWidget {
  const _DebtListView({
    required this.type,
    required this.records,
    required this.showArchived,
    required this.walletNames,
    required this.paidTotals,
    required this.isVisible,
    required this.currencyFormat,
    required this.localeReady,
    required this.onCreate,
    required this.onOpen,
  });

  final DebtType type;
  final List<DebtRecord> records;
  final bool showArchived;
  final Map<String, String> walletNames;
  final Map<String, double> paidTotals;
  final bool isVisible;
  final NumberFormat currencyFormat;
  final bool localeReady;
  final VoidCallback onCreate;
  final ValueChanged<DebtRecord> onOpen;

  @override
  Widget build(BuildContext context) {
    final items = records
        .where((r) => r.type == type && r.isArchived == showArchived)
        .toList(growable: false);

    if (items.isEmpty) {
      return _EmptyState(
        type: type,
        showArchived: showArchived,
        onCreate: onCreate,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final record = items[index];
        final paid = paidTotals[record.uuid] ?? 0;
        final status = computeDebtStatus(
          initialAmount: record.initialAmount,
          paidAmount: paid,
        );
        final remaining = debtRemainingAmount(
          initialAmount: record.initialAmount,
          paidAmount: paid,
        );
        final walletName = record.walletUuid == null
            ? null
            : walletNames[record.walletUuid];
        return _DebtTile(
          record: record,
          status: status,
          remaining: remaining,
          walletLabel: record.mode == DebtRecordMode.unlinkedWallet
              ? 'Tanpa dompet'
              : (walletName ?? 'Dompet terhapus'),
          isVisible: isVisible,
          currencyFormat: currencyFormat,
          localeReady: localeReady,
          onTap: () => onOpen(record),
        );
      },
    );
  }
}

class _DebtTile extends StatelessWidget {
  const _DebtTile({
    required this.record,
    required this.status,
    required this.remaining,
    required this.walletLabel,
    required this.isVisible,
    required this.currencyFormat,
    required this.localeReady,
    required this.onTap,
  });

  final DebtRecord record;
  final DebtStatus status;
  final double remaining;
  final String walletLabel;
  final bool isVisible;
  final NumberFormat currencyFormat;
  final bool localeReady;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDebt = record.type == DebtType.debt;
    final accent = isDebt ? Colors.orange.shade800 : theme.colorScheme.primary;

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isDebt
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  size: 22,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            record.personName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusChip(status: status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        formatIdDate(
                          record.borrowedAt,
                          'd MMM yyyy',
                          ready: localeReady,
                        ),
                        walletLabel,
                      ].join(' • '),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isVisible
                          ? 'Rp${currencyFormat.format(remaining)}'
                          : 'Rp ******',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final DebtStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color) = switch (status) {
      DebtStatus.belumDibayar => ('Belum Dibayar', Colors.orange.shade800),
      DebtStatus.sebagian => ('Sebagian', Colors.blue.shade700),
      DebtStatus.lunas => ('Lunas', Colors.green.shade700),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.type,
    required this.showArchived,
    required this.onCreate,
  });

  final DebtType type;
  final bool showArchived;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDebt = type == DebtType.debt;
    final title = showArchived
        ? 'Arsip kosong'
        : isDebt
        ? 'Belum ada utang'
        : 'Belum ada piutang';
    final subtitle = showArchived
        ? 'Catatan yang diarsipkan akan muncul di sini.'
        : isDebt
        ? 'Catat uang yang kamu pinjam dari orang lain 👇'
        : 'Catat uang yang kamu pinjamkan kepada orang lain 👇';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.5,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                showArchived
                    ? Icons.inventory_2_outlined
                    : Icons.handshake_outlined,
                size: 48,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (!showArchived) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: Text(isDebt ? 'Catat utang' : 'Catat piutang'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Gagal memuat catatan',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}
