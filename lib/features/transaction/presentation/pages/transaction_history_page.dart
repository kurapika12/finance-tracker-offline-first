import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/network/connectivity_provider.dart';
import '../../../../core/preferences/balance_visibility_provider.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../../core/utils/greeting.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../../core/utils/period_filter.dart';
import '../../../../core/widgets/period_filter_bar.dart';
import '../../../debt/presentation/pages/debt_list_page.dart';
import '../../../debt/presentation/providers/debt_list_provider.dart';
import '../../../debt/presentation/providers/debt_payment_list_provider.dart';
import '../../../debt/presentation/widgets/debt_summary_card.dart';
import '../../../profile/presentation/providers/user_provider.dart';
import '../../../transfer/presentation/pages/transfer_list_page.dart';
import '../../../wallet/domain/wallet_balance.dart';
import '../../../wallet/presentation/pages/wallet_list_page.dart';
import '../../../wallet/presentation/providers/wallet_balances_provider.dart';
import '../../../wallet/presentation/providers/wallet_list_provider.dart';
import '../../data/models/transaction_model.dart';
import '../../domain/transaction_summary.dart';
import '../providers/sync_status_provider.dart';
import '../providers/period_filter_provider.dart';
import '../providers/transaction_filter_provider.dart';
import '../providers/transaction_list_provider.dart';
import 'add_transaction_page.dart';

class TransactionHistoryPage extends ConsumerWidget {
  const TransactionHistoryPage({super.key, this.onProfileTap});

  final VoidCallback? onProfileTap;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  IconData _categoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'makanan':
      case 'makan':
        return Icons.restaurant_rounded;
      case 'transportasi':
        return Icons.directions_car_rounded;
      case 'gaji':
        return Icons.work_rounded;
      case 'belanja':
        return Icons.shopping_bag_rounded;
      case 'tagihan':
        return Icons.receipt_long_rounded;
      case 'kesehatan':
        return Icons.favorite_rounded;
      case 'pendidikan':
        return Icons.school_rounded;
      case 'hiburan':
        return Icons.movie_rounded;
      case 'bonus':
        return Icons.card_giftcard_rounded;
      case 'bisnis':
        return Icons.business_center_rounded;
      case 'hadiah':
        return Icons.redeem_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    showAppToast(
      context,
      message,
      icon: isError
          ? Icons.error_outline_rounded
          : Icons.check_circle_outline_rounded,
      accent: isError ? Colors.red.shade400 : Colors.green.shade400,
      duration: const Duration(milliseconds: 1300),
    );
  }

  void _showDeleteSnackBar(
    BuildContext context,
    WidgetRef ref,
    TransactionModel deleted,
  ) {
    showAppToast(
      context,
      'Transaksi dihapus',
      icon: Icons.delete_outline_rounded,
      accent: Colors.red.shade300,
      actionLabel: 'Urungkan',
      onAction: () {
        ref.read(transactionListProvider.notifier).restore(deleted);
      },
      duration: const Duration(seconds: 3),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, TransactionModel t) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: Text(
          '${t.category} • Rp${_currencyFormat.format(t.amount)}\nTindakan ini menghapus dari riwayat lokal dan server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Color _syncColor(SyncStatus status) {
    switch (status) {
      case SyncStatus.synced:
        return Colors.green.shade700;
      case SyncStatus.failed:
        return Colors.red.shade700;
      case SyncStatus.pending:
        return Colors.orange.shade700;
    }
  }

  IconData _syncIcon(SyncStatus status) {
    switch (status) {
      case SyncStatus.synced:
        return Icons.cloud_done_outlined;
      case SyncStatus.failed:
        return Icons.cloud_off_outlined;
      case SyncStatus.pending:
        return Icons.cloud_upload_outlined;
    }
  }

  Future<void> _openAddTransaction(
    BuildContext context, {
    TransactionModel? existingTransaction,
  }) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddTransactionPage(existingTransaction: existingTransaction),
      ),
    );

    if (result == true && context.mounted) {
      _showSnackBar(
        context,
        existingTransaction != null
            ? 'Transaksi berhasil diperbarui'
            : 'Transaksi berhasil ditambahkan',
      );
    }
  }

  Future<void> _handleSync(BuildContext context, WidgetRef ref) async {
    final imported = await ref
        .read(transactionListProvider.notifier)
        .syncWithSheet();
    if (!context.mounted) return;
    if (imported == null) {
      _showSnackBar(
        context,
        'Sync gagal. Periksa koneksi & URL Spreadsheet.',
        isError: true,
      );
    } else if (imported == 0) {
      _showSnackBar(context, 'Semua data sudah sinkron');
    } else {
      _showSnackBar(context, '$imported transaksi baru dari Spreadsheet');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactionsAsync = ref.watch(transactionListProvider);
    final isOnlineAsync = ref.watch(isOnlineProvider);
    final nameAsync = ref.watch(userNameProvider);
    final selectedCategory = ref.watch(selectedCategoryFilterProvider);
    final period = ref.watch(periodFilterProvider);
    final periodRange = resolvePeriodRange(period);
    final balancesAsync = ref.watch(walletBalancesProvider);
    final syncStatus = ref.watch(syncStatusProvider).valueOrNull;
    final isSyncing = syncStatus?.isSyncing ?? false;
    final lastSyncAt = syncStatus?.lastSyncAt;
    // Watch saja (tanpa await): memicu rebuild otomatis saat locale siap.
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;
    final theme = Theme.of(context);
    final isOnline = isOnlineAsync.valueOrNull ?? true;
    final userName = nameAsync.valueOrNull ?? '';
    final greeting = greetingFor(DateTime.now());

    // Peta uuid -> nama dompet untuk label ringkas di daftar transaksi.
    final walletNames = <String, String>{};
    for (final wallet
        in ref.watch(walletListProvider).valueOrNull ?? const []) {
      walletNames[wallet.uuid] = wallet.name;
    }

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: RefreshIndicator(
        onRefresh: () => _handleSync(context, ref),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _Header(
                greeting: greeting,
                userName: userName,
                isOnline: isOnline,
                localeReady: localeReady,
                isSyncing: isSyncing,
                lastSyncAt: lastSyncAt,
                onProfileTap: onProfileTap,
                onSyncTap: () => _handleSync(context, ref),
              ),
            ),
            transactionsAsync.when(
              data: (transactions) {
                final pendingCount = transactions
                    .where((t) => t.syncStatus != SyncStatus.synced)
                    .length;

                // Filter periode (berlaku untuk statistik + daftar), lalu
                // ringkas income/expense dalam satu pemindaian — transfer,
                // utang/piutang, dan pembayaran tidak ikut (hanya
                // TransactionModel yang masuk, lihat ADR-017).
                final periodData = filterAndSummarize(
                  transactions,
                  range: periodRange,
                );

                // Daftar kategori unik untuk chip filter (dari transaksi
                // pada periode yang sedang dipilih).
                final categories =
                    periodData.transactions
                        .map((t) => t.category)
                        .toSet()
                        .toList()
                      ..sort(
                        (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
                      );

                final filtered = selectedCategory == null
                    ? periodData
                    : filterAndSummarize(
                        periodData.transactions,
                        category: selectedCategory,
                      );
                final summary = filtered.summary;

                // Header daftar + kartu saldo tetap satu kotak; tile transaksi
                // dibangun lazy oleh SliverList (bukan shrinkWrap) supaya
                // riwayat panjang tidak membuat frame turun saat scroll.
                return SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                            child: PeriodFilterBar(
                              selected: period,
                              onSelected: (value) =>
                                  ref
                                          .read(periodFilterProvider.notifier)
                                          .state =
                                      value,
                            ),
                          ),
                          _BalanceCard(
                            balancesAsync: balancesAsync,
                            income: summary.income,
                            expense: summary.expense,
                            periodLabel: period.label,
                            categoryLabel: selectedCategory,
                            currencyFormat: _currencyFormat,
                            onWalletTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const WalletListPage(),
                              ),
                            ),
                            onTransferTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const TransferListPage(),
                              ),
                            ),
                            onBalancesRetry: () =>
                                ref.invalidate(walletBalancesProvider),
                          ),
                          if (!isOnline) const _OfflineStrip(),
                          if (pendingCount > 0)
                            _PendingStrip(
                              count: pendingCount,
                              onTap: () => ref
                                  .read(transactionListProvider.notifier)
                                  .retryPending(),
                            ),
                          DebtSummaryCard(
                            currencyFormat: _currencyFormat,
                            onOpen: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const DebtListPage(),
                              ),
                            ),
                            onRetry: () {
                              ref.invalidate(debtListProvider);
                              ref.invalidate(debtPaymentListProvider);
                            },
                          ),
                          _WalletSummaryCard(
                            balancesAsync: balancesAsync,
                            currencyFormat: _currencyFormat,
                            onOpen: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const WalletListPage(),
                              ),
                            ),
                            onRetry: () =>
                                ref.invalidate(walletBalancesProvider),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                            child: Row(
                              children: [
                                Text(
                                  selectedCategory == null
                                      ? 'Transaksi terakhir'
                                      : 'Hasil filter',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    '${summary.count}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (categories.isNotEmpty)
                            _CategoryFilterBar(
                              categories: categories,
                              selected: selectedCategory,
                              onSelected: (value) =>
                                  ref
                                          .read(
                                            selectedCategoryFilterProvider
                                                .notifier,
                                          )
                                          .state =
                                      value,
                              iconFor: _categoryIcon,
                            ),
                        ],
                      ),
                    ),
                    if (transactions.isEmpty)
                      const SliverToBoxAdapter(child: _EmptyState())
                    else if (periodData.transactions.isEmpty)
                      SliverToBoxAdapter(
                        child: _NoFilterResult(
                          message:
                              'Tidak ada transaksi pada periode '
                              '"${period.label}".',
                          actionLabel: 'Tampilkan semua waktu',
                          onAction: () =>
                              ref.read(periodFilterProvider.notifier).state =
                                  PeriodFilter.allTime,
                        ),
                      )
                    else if (filtered.transactions.isEmpty)
                      SliverToBoxAdapter(
                        child: _NoFilterResult(
                          message:
                              'Tidak ada transaksi kategori '
                              '"$selectedCategory" pada periode '
                              '"${period.label}".',
                          actionLabel: 'Tampilkan semua',
                          onAction: () =>
                              ref
                                      .read(
                                        selectedCategoryFilterProvider.notifier,
                                      )
                                      .state =
                                  null,
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            childCount: filtered.transactions.length,
                            (context, index) {
                              final t = filtered.transactions[index];
                              final isIncome = t.type == TransactionType.income;
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom:
                                      index == filtered.transactions.length - 1
                                      ? 0
                                      : 8,
                                ),
                                child: Dismissible(
                                  key: Key(t.uuid),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.red.shade400,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    child: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.white,
                                    ),
                                  ),
                                  confirmDismiss: (_) =>
                                      _confirmDelete(context, t),
                                  onDismissed: (_) {
                                    ref
                                        .read(transactionListProvider.notifier)
                                        .delete(t.uuid);
                                    _showDeleteSnackBar(context, ref, t);
                                  },
                                  child: _TransactionTile(
                                    transaction: t,
                                    isIncome: isIncome,
                                    icon: _categoryIcon(t.category),
                                    syncIcon: _syncIcon(t.syncStatus),
                                    syncColor: _syncColor(t.syncStatus),
                                    currencyFormat: _currencyFormat,
                                    localeReady: localeReady,
                                    walletName: t.walletUuid == null
                                        ? null
                                        : walletNames[t.walletUuid],
                                    onTap: () => _openAddTransaction(
                                      context,
                                      existingTransaction: t,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                );
              },
              loading: () => const SliverToBoxAdapter(
                child: SizedBox(
                  height: 300,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: SizedBox(
                  height: 300,
                  child: Center(child: Text('Error: $e')),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddTransaction(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah'),
      ),
    );
  }
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.iconFor,
  });

  final List<String> categories;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final IconData Function(String) iconFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            final active = selected == null;
            return FilterChip(
              label: const Text('Semua'),
              avatar: Icon(
                Icons.apps_rounded,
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
          final category = categories[index - 1];
          final active = selected?.toLowerCase() == category.toLowerCase();
          return FilterChip(
            label: Text(category),
            avatar: Icon(
              iconFor(category),
              size: 16,
              color: active
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.primary,
            ),
            selected: active,
            showCheckmark: false,
            onSelected: (_) => onSelected(active ? null : category),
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

class _NoFilterResult extends StatelessWidget {
  const _NoFilterResult({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 48,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.greeting,
    required this.userName,
    required this.isOnline,
    required this.isSyncing,
    required this.lastSyncAt,
    required this.onSyncTap,
    required this.localeReady,
    this.onProfileTap,
  });

  final String greeting;
  final String userName;
  final bool isOnline;
  final bool isSyncing;
  final DateTime? lastSyncAt;
  final VoidCallback onSyncTap;
  final bool localeReady;
  final VoidCallback? onProfileTap;

  String _lastSyncLabel(DateTime? lastSyncAt) {
    if (lastSyncAt == null) return 'Belum pernah sync';
    final now = DateTime.now();
    final sameDay =
        lastSyncAt.year == now.year &&
        lastSyncAt.month == now.month &&
        lastSyncAt.day == now.day;
    final pattern = sameDay ? 'HH:mm' : 'd MMM, HH:mm';
    return 'Terakhir sync '
        '${formatIdDate(lastSyncAt, pattern, ready: localeReady)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayName = userName.trim().isEmpty ? 'teman' : userName.trim();
    final initial = displayName.isEmpty ? '?' : displayName[0].toUpperCase();

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 8,
        20,
        20,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.colorScheme.primary, theme.colorScheme.tertiary],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: onProfileTap,
            child: CircleAvatar(
              radius: 22,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.wallet_rounded,
                      color: Colors.white70,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'DuitKu',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatIdDate(
                        DateTime.now(),
                        'EEEE, d MMM yyyy',
                        ready: localeReady,
                      ),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                    if (!isOnline) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Offline',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$greeting, $displayName! 👋',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _lastSyncLabel(lastSyncAt),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: isSyncing ? null : onSyncTap,
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: isSyncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(
                      Icons.sync_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends ConsumerWidget {
  const _BalanceCard({
    required this.balancesAsync,
    required this.income,
    required this.expense,
    required this.periodLabel,
    required this.categoryLabel,
    required this.currencyFormat,
    required this.onWalletTap,
    required this.onTransferTap,
    required this.onBalancesRetry,
  });

  /// Saldo seluruh dompet (termasuk arsip) — sumber angka "Total saldo".
  final AsyncValue<List<WalletBalance>> balancesAsync;

  /// Pemasukan/pengeluaran pada periode (+ kategori) yang sedang dipilih.
  final double income;
  final double expense;
  final String periodLabel;
  final String? categoryLabel;
  final NumberFormat currencyFormat;
  final VoidCallback onWalletTap;
  final VoidCallback onTransferTap;
  final VoidCallback onBalancesRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;
    final net = income - expense;
    final scopeLabel = categoryLabel == null
        ? periodLabel
        : '$periodLabel • $categoryLabel';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Total saldo',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onTransferTap,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: theme.colorScheme.tertiary,
                ),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: const Text(
                  'Transfer',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: onWalletTap,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: theme.colorScheme.primary,
                ),
                icon: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 16,
                ),
                label: const Text(
                  'Dompet',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                onPressed: () =>
                    ref.read(balanceVisibilityProvider.notifier).toggle(),
                tooltip: isVisible ? 'Sembunyikan saldo' : 'Tampilkan saldo',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: Icon(
                  isVisible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Angka saldo hanya ditampilkan setelah benar-benar dihitung —
          // tidak ada placeholder palsu saat memuat/gagal.
          balancesAsync.when(
            loading: () => const SizedBox(
              height: 40,
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 16,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Saldo gagal dimuat.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: onBalancesRetry,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      'Coba lagi',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            data: (balances) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                isVisible
                    ? 'Rp${currencyFormat.format(calculateTotalWalletBalance(balances))}'
                    : 'Rp ******',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _FlowTile(
                        icon: Icons.arrow_downward_rounded,
                        label: 'Masuk',
                        amount: income,
                        color: Colors.green.shade700,
                        currencyFormat: currencyFormat,
                        isVisible: isVisible,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                    Expanded(
                      child: _FlowTile(
                        icon: Icons.arrow_upward_rounded,
                        label: 'Keluar',
                        amount: expense,
                        color: Colors.red.shade700,
                        currencyFormat: currencyFormat,
                        isVisible: isVisible,
                      ),
                    ),
                  ],
                ),
                Container(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Selisih • $scopeLabel',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isVisible
                            ? '${net >= 0 ? '+' : '-'} '
                                  'Rp${currencyFormat.format(net.abs())}'
                            : 'Rp ******',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: net >= 0
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                        ),
                      ),
                    ],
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

/// Kartu ringkasan dompet di Dashboard: daftar dompet **aktif** + saldo
/// masing-masing, total seluruh dompet (termasuk arsip yang masih punya
/// saldo), dan akses menuju halaman Dompet.
class _WalletSummaryCard extends ConsumerWidget {
  const _WalletSummaryCard({
    required this.balancesAsync,
    required this.currencyFormat,
    required this.onOpen,
    required this.onRetry,
  });

  final AsyncValue<List<WalletBalance>> balancesAsync;
  final NumberFormat currencyFormat;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  /// Batas baris dompet sebelum tautan "lihat lainnya" — menjaga dashboard
  /// tetap ringkas.
  static const _maxShown = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;
    String amount(double value) =>
        isVisible ? 'Rp${currencyFormat.format(value)}' : 'Rp ******';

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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: balancesAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          ),
          error: (error, _) => Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Daftar dompet gagal dimuat.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('Coba lagi', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          data: (balances) {
            final active = balances
                .where((item) => !item.wallet.isArchived)
                .toList(growable: false);
            final total = calculateTotalWalletBalance(balances);
            final activeTotal = calculateTotalWalletBalance(active);
            final archivedExtra = total - activeTotal;
            final shown = active.length > _maxShown
                ? active.sublist(0, _maxShown)
                : active;
            final hiddenCount = active.length - shown.length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Ringkasan dompet',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: onOpen,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text(
                        'Lihat semua',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (active.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: Text(
                      'Belum ada dompet aktif.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else ...[
                  for (final item in shown)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer
                                  .withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.wallet.name,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            amount(item.balance),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (hiddenCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onOpen,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            'Lihat $hiddenCount dompet lainnya →',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total saldo seluruh dompet',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      amount(total),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (archivedExtra > 0.5)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Termasuk ${amount(archivedExtra)} dari dompet arsip.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FlowTile extends StatelessWidget {
  const _FlowTile({
    required this.icon,
    required this.label,
    required this.amount,
    required this.color,
    required this.currencyFormat,
    required this.isVisible,
  });

  final IconData icon;
  final String label;
  final double amount;
  final Color color;
  final NumberFormat currencyFormat;
  final bool isVisible;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 8),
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
                Text(
                  isVisible
                      ? 'Rp${currencyFormat.format(amount)}'
                      : 'Rp ******',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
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

class _OfflineStrip extends StatelessWidget {
  const _OfflineStrip();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(
            Icons.wifi_off_outlined,
            size: 16,
            color: Colors.orange.shade900,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Offline — data tersimpan lokal dan akan di-sync otomatis.',
              style: TextStyle(color: Colors.orange.shade900, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingStrip extends StatelessWidget {
  const _PendingStrip({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.shade200),
          ),
          child: Row(
            children: [
              Icon(
                Icons.cloud_upload_outlined,
                size: 16,
                color: Colors.orange.shade800,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$count transaksi belum ter-sync. Tap untuk coba lagi.',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.transaction,
    required this.isIncome,
    required this.icon,
    required this.syncIcon,
    required this.syncColor,
    required this.currencyFormat,
    required this.localeReady,
    required this.onTap,
    this.walletName,
  });

  final TransactionModel transaction;
  final bool isIncome;
  final IconData icon;
  final IconData syncIcon;
  final Color syncColor;
  final NumberFormat currencyFormat;
  final bool localeReady;
  final VoidCallback onTap;
  final String? walletName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = transaction;
    final amountColor = isIncome ? Colors.green.shade700 : Colors.red.shade700;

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
                  color: amountColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: amountColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.category,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      walletName == null
                          ? formatIdDate(
                              t.date,
                              'd MMM yyyy',
                              ready: localeReady,
                            )
                          : '${formatIdDate(t.date, 'd MMM yyyy', ready: localeReady)} • $walletName',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (t.note != null && t.note!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        t.note!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isIncome ? '+' : '-'} Rp${currencyFormat.format(t.amount)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: amountColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Icon(
                    syncIcon,
                    size: 14,
                    color: syncColor,
                    semanticLabel: 'Status sync: ${t.syncStatus.name}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.receipt_long_rounded,
              size: 48,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Belum ada transaksi',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Yuk catat pemasukan atau pengeluaran pertamamu 👇',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
