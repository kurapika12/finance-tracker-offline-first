import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/preferences/balance_visibility_provider.dart';
import '../../../../core/utils/app_toast.dart';
import '../../data/models/wallet_model.dart';
import '../../domain/wallet_balance.dart';
import '../../../transfer/presentation/pages/transfer_list_page.dart';
import '../providers/wallet_balances_provider.dart';
import '../providers/wallet_list_provider.dart';
import 'wallet_form_page.dart';

class WalletListPage extends ConsumerWidget {
  const WalletListPage({super.key});

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  void _showToast(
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
      duration: const Duration(milliseconds: 1500),
    );
  }

  Future<void> _openForm(
    BuildContext context, {
    WalletModel? existingWallet,
  }) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => WalletFormPage(existingWallet: existingWallet),
      ),
    );
    if (result == true && context.mounted) {
      _showToast(
        context,
        existingWallet != null ? 'Dompet diperbarui' : 'Dompet ditambahkan',
      );
    }
  }

  Future<void> _setDefault(
    BuildContext context,
    WidgetRef ref,
    WalletModel wallet,
  ) async {
    try {
      await ref.read(walletListProvider.notifier).setDefaultWallet(wallet.uuid);
      if (context.mounted) _showToast(context, '${wallet.name} jadi default');
    } catch (e) {
      if (context.mounted) _showToast(context, '$e', isError: true);
    }
  }

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    WalletModel wallet,
  ) async {
    if (!wallet.isArchived) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Arsipkan dompet?'),
          content: Text(
            '"${wallet.name}" disembunyikan dari form transaksi. '
            'Riwayat transaksinya tetap aman dan bisa diaktifkan lagi.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade600,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Arsipkan'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final notifier = ref.read(walletListProvider.notifier);
      if (wallet.isArchived) {
        await notifier.unarchiveWallet(wallet.uuid);
        if (context.mounted) _showToast(context, '${wallet.name} diaktifkan');
      } else {
        await notifier.archiveWallet(wallet.uuid);
        if (context.mounted) _showToast(context, '${wallet.name} diarsipkan');
      }
    } catch (e) {
      if (context.mounted) _showToast(context, '$e', isError: true);
    }
  }

  Future<void> _onMenuSelected(
    BuildContext context,
    WidgetRef ref,
    WalletModel wallet,
    _WalletAction action,
  ) async {
    switch (action) {
      case _WalletAction.edit:
        await _openForm(context, existingWallet: wallet);
      case _WalletAction.setDefault:
        await _setDefault(context, ref, wallet);
      case _WalletAction.archive:
        await _toggleArchive(context, ref, wallet);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final balancesAsync = ref.watch(walletBalancesProvider);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Dompet'),
            Text(
              'Saldo awal + pemasukan - pengeluaran ± transfer',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Transfer antar dompet',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TransferListPage()),
            ),
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: balancesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(walletBalancesProvider),
        ),
        data: (balances) {
          if (balances.isEmpty) return const _EmptyState();
          return _WalletList(
            balances: balances,
            isVisible: isVisible,
            currencyFormat: _currencyFormat,
            onEdit: (wallet) => _openForm(context, existingWallet: wallet),
            onMenuAction: (wallet, action) =>
                _onMenuSelected(context, ref, wallet, action),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah'),
      ),
    );
  }
}

enum _WalletAction { edit, setDefault, archive }

class _WalletList extends StatelessWidget {
  const _WalletList({
    required this.balances,
    required this.isVisible,
    required this.currencyFormat,
    required this.onEdit,
    required this.onMenuAction,
  });

  final List<WalletBalance> balances;
  final bool isVisible;
  final NumberFormat currencyFormat;
  final ValueChanged<WalletModel> onEdit;
  final void Function(WalletModel, _WalletAction) onMenuAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = balances
        .where((item) => !item.wallet.isArchived)
        .toList(growable: false);
    final archived = balances
        .where((item) => item.wallet.isArchived)
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        _TotalCard(
          balances: active,
          isVisible: isVisible,
          currencyFormat: currencyFormat,
        ),
        const SizedBox(height: 16),
        Text(
          'Dompet aktif (${active.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in active) ...[
          _WalletTile(
            balance: item,
            isVisible: isVisible,
            currencyFormat: currencyFormat,
            onTap: () => onEdit(item.wallet),
            onAction: (action) => onMenuAction(item.wallet, action),
          ),
          const SizedBox(height: 8),
        ],
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Diarsipkan (${archived.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in archived) ...[
            _WalletTile(
              balance: item,
              isVisible: isVisible,
              currencyFormat: currencyFormat,
              onTap: () => onEdit(item.wallet),
              onAction: (action) => onMenuAction(item.wallet, action),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({
    required this.balances,
    required this.isVisible,
    required this.currencyFormat,
  });

  final List<WalletBalance> balances;
  final bool isVisible;
  final NumberFormat currencyFormat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = calculateTotalWalletBalance(balances);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.colorScheme.primary, theme.colorScheme.tertiary],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Total saldo semua dompet',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Text(
            isVisible ? 'Rp${currencyFormat.format(total)}' : 'Rp ******',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${balances.length} dompet aktif',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _WalletTile extends StatelessWidget {
  const _WalletTile({
    required this.balance,
    required this.isVisible,
    required this.currencyFormat,
    required this.onTap,
    required this.onAction,
  });

  final WalletBalance balance;
  final bool isVisible;
  final NumberFormat currencyFormat;
  final VoidCallback onTap;
  final ValueChanged<_WalletAction> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wallet = balance.wallet;
    final isNegative = balance.balance < 0;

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
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.55,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  walletTypeIcons[wallet.type] ?? Icons.wallet_outlined,
                  size: 22,
                  color: theme.colorScheme.primary,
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
                            wallet.name,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (wallet.isDefault) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Default',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                        if (wallet.isArchived) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Arsip',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      walletPresetLabels[wallet.type] ?? '-',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isVisible
                          ? 'Rp${currencyFormat.format(balance.balance)}'
                          : 'Rp ******',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isNegative ? Colors.red.shade700 : null,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_WalletAction>(
                onSelected: (action) => onAction(action),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: _WalletAction.edit,
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Edit'),
                      ],
                    ),
                  ),
                  if (!wallet.isDefault && !wallet.isArchived)
                    const PopupMenuItem(
                      value: _WalletAction.setDefault,
                      child: Row(
                        children: [
                          Icon(Icons.star_outline_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Jadikan default'),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: _WalletAction.archive,
                    child: Row(
                      children: [
                        Icon(
                          wallet.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Text(wallet.isArchived ? 'Aktifkan' : 'Arsipkan'),
                      ],
                    ),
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

class _EmptyState extends ConsumerWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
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
                Icons.account_balance_wallet_outlined,
                size: 48,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Belum ada dompet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Buat dompet pertamamu untuk mulai memisahkan '
              'keuangan 👇',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                final result = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const WalletFormPage()),
                );
                if (result == true && context.mounted) {
                  showAppToast(
                    context,
                    'Dompet ditambahkan',
                    icon: Icons.check_circle_outline_rounded,
                    accent: Colors.green.shade400,
                    duration: const Duration(milliseconds: 1500),
                  );
                }
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Buat dompet'),
            ),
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
              'Gagal memuat dompet',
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
