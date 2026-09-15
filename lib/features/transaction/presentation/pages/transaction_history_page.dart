import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/network/connectivity_provider.dart';
import '../../../../core/utils/greeting.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../profile/presentation/providers/user_provider.dart';
import '../../data/models/transaction_model.dart';
import '../providers/transaction_filter_provider.dart';
import '../providers/transaction_list_provider.dart';
import 'add_transaction_page.dart';

class TransactionHistoryPage extends ConsumerWidget {
  const TransactionHistoryPage({super.key, this.onProfileTap});

  final VoidCallback? onProfileTap;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  double _calculateBalance(List<TransactionModel> transactions) {
    return transactions.fold<double>(
      0,
      (sum, t) =>
          sum + (t.type == TransactionType.income ? t.amount : -t.amount),
    );
  }

  double _sumByType(List<TransactionModel> transactions, TransactionType type) {
    return transactions
        .where((t) => t.type == type)
        .fold<double>(0, (sum, t) => sum + t.amount);
  }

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade600 : Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showDeleteSnackBar(
    BuildContext context,
    WidgetRef ref,
    TransactionModel deleted,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Transaksi berhasil dihapus'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () {
            ref.read(transactionListProvider.notifier).restore(deleted);
          },
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(
    BuildContext context,
    TransactionModel t,
  ) async {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactionsAsync = ref.watch(transactionListProvider);
    final isOnlineAsync = ref.watch(isOnlineProvider);
    final nameAsync = ref.watch(userNameProvider);
    final selectedCategory = ref.watch(selectedCategoryFilterProvider);
    // Watch saja (tanpa await): memicu rebuild otomatis saat locale siap.
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;
    final theme = Theme.of(context);
    final isOnline = isOnlineAsync.valueOrNull ?? true;
    final userName = nameAsync.valueOrNull ?? '';
    final greeting = greetingFor(DateTime.now());

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _Header(
              greeting: greeting,
              userName: userName,
              isOnline: isOnline,
              localeReady: localeReady,
              onProfileTap: onProfileTap,
              onSyncTap: () async {
                await ref
                    .read(transactionListProvider.notifier)
                    .retryPending();
                if (context.mounted) {
                  _showSnackBar(context, 'Sync ulang selesai');
                }
              },
            ),
          ),
          SliverToBoxAdapter(
            child: transactionsAsync.when(
              data: (transactions) {
                final balance = _calculateBalance(transactions);
                final income = _sumByType(transactions, TransactionType.income);
                final expense = _sumByType(
                  transactions,
                  TransactionType.expense,
                );
                final pendingCount = transactions
                    .where((t) => t.syncStatus != SyncStatus.synced)
                    .length;

                // Daftar kategori unik untuk chip filter.
                final categories = transactions
                    .map((t) => t.category)
                    .toSet()
                    .toList()
                  ..sort(
                    (a, b) =>
                        a.toLowerCase().compareTo(b.toLowerCase()),
                  );

                final filtered = selectedCategory == null
                    ? transactions
                    : transactions
                        .where(
                          (t) =>
                              t.category.toLowerCase() ==
                              selectedCategory.toLowerCase(),
                        )
                        .toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BalanceCard(
                      balance: balance,
                      income: income,
                      expense: expense,
                      currencyFormat: _currencyFormat,
                    ),
                    if (!isOnline) const _OfflineStrip(),
                    if (pendingCount > 0)
                      _PendingStrip(
                        count: pendingCount,
                        onTap: () => ref
                            .read(transactionListProvider.notifier)
                            .retryPending(),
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
                              '${filtered.length}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onPrimaryContainer,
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
                        onSelected: (value) => ref
                            .read(selectedCategoryFilterProvider.notifier)
                            .state = value,
                        iconFor: _categoryIcon,
                      ),
                    if (transactions.isEmpty)
                      const _EmptyState()
                    else if (filtered.isEmpty)
                      _NoFilterResult(
                        category: selectedCategory ?? '',
                        onReset: () => ref
                            .read(selectedCategoryFilterProvider.notifier)
                            .state = null,
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final t = filtered[index];
                          final isIncome = t.type == TransactionType.income;
                          return Dismissible(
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
                                  .read(
                                    transactionListProvider.notifier,
                                  )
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
                              onTap: () => _openAddTransaction(
                                context,
                                existingTransaction: t,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                );
              },
              loading: () => const SizedBox(
                height: 300,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SizedBox(
                height: 300,
                child: Center(child: Text('Error: $e')),
              ),
            ),
          ),
        ],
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
        separatorBuilder: (_, __) => const SizedBox(width: 8),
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
            onSelected: (_) =>
                onSelected(active ? null : category),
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
  const _NoFilterResult({required this.category, required this.onReset});

  final String category;
  final VoidCallback onReset;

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
            'Tidak ada transaksi "$category"',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onReset,
            child: const Text('Tampilkan semua'),
          ),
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
    required this.onSyncTap,
    required this.localeReady,
    this.onProfileTap,
  });

  final String greeting;
  final String userName;
  final bool isOnline;
  final VoidCallback onSyncTap;
  final bool localeReady;
  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayName =
        userName.trim().isEmpty ? 'teman' : userName.trim();
    final initial =
        displayName.isEmpty ? '?' : displayName[0].toUpperCase();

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
          colors: [
            theme.colorScheme.primary,
            theme.colorScheme.tertiary,
          ],
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: onProfileTap,
            child: CircleAvatar(
              radius: 22,
              backgroundColor: Colors.white.withOpacity(0.25),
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
                          color: Colors.white.withOpacity(0.25),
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
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onSyncTap,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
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

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.income,
    required this.expense,
    required this.currencyFormat,
  });

  final double balance;
  final double income;
  final double expense;
  final NumberFormat currencyFormat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withOpacity(0.1),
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
              Icon(
                Icons.visibility_outlined,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Rp${currencyFormat.format(balance)}',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withOpacity(0.5),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _FlowTile(
                    icon: Icons.arrow_downward_rounded,
                    label: 'Masuk',
                    amount: income,
                    color: Colors.green.shade700,
                    currencyFormat: currencyFormat,
                  ),
                ),
                Container(
                  width: 1,
                  height: 40,
                  color:
                      theme.colorScheme.outlineVariant.withOpacity(0.5),
                ),
                Expanded(
                  child: _FlowTile(
                    icon: Icons.arrow_upward_rounded,
                    label: 'Keluar',
                    amount: expense,
                    color: Colors.red.shade700,
                    currencyFormat: currencyFormat,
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

class _FlowTile extends StatelessWidget {
  const _FlowTile({
    required this.icon,
    required this.label,
    required this.amount,
    required this.color,
    required this.currencyFormat,
  });

  final IconData icon;
  final String label;
  final double amount;
  final Color color;
  final NumberFormat currencyFormat;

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
              color: color.withOpacity(0.12),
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
                  'Rp${currencyFormat.format(amount)}',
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
              style: TextStyle(
                color: Colors.orange.shade900,
                fontSize: 12,
              ),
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
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.orange.shade900,
                  ),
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
  });

  final TransactionModel transaction;
  final bool isIncome;
  final IconData icon;
  final IconData syncIcon;
  final Color syncColor;
  final NumberFormat currencyFormat;
  final bool localeReady;
  final VoidCallback onTap;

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
              color: theme.colorScheme.outlineVariant.withOpacity(0.4),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: amountColor.withOpacity(0.1),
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
                      formatIdDate(t.date, 'd MMM yyyy', ready: localeReady),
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
              color: theme.colorScheme.primaryContainer.withOpacity(0.5),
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
