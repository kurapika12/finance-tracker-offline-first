import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/preferences/balance_visibility_provider.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../wallet/presentation/pages/wallet_form_page.dart';
import '../../../wallet/presentation/providers/wallet_list_provider.dart';
import '../../data/models/transfer_model.dart';
import '../providers/transfer_list_provider.dart';
import 'transfer_form_page.dart';

/// Riwayat transfer antar-dompet: lihat detail, edit, hapus.
class TransferListPage extends ConsumerWidget {
  const TransferListPage({super.key});

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  void _showToast(
    BuildContext context,
    String message, {
    bool isError = false,
    VoidCallback? onAction,
    String? actionLabel,
  }) {
    showAppToast(
      context,
      message,
      icon: isError
          ? Icons.error_outline_rounded
          : Icons.check_circle_outline_rounded,
      accent: isError ? Colors.red.shade400 : Colors.green.shade400,
      onAction: onAction,
      actionLabel: actionLabel,
      duration: Duration(milliseconds: onAction == null ? 1500 : 3000),
    );
  }

  Future<void> _openForm(
    BuildContext context, {
    TransferModel? existingTransfer,
  }) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TransferFormPage(existingTransfer: existingTransfer),
      ),
    );
    if (result == true && context.mounted) {
      _showToast(
        context,
        existingTransfer != null ? 'Transfer diperbarui' : 'Transfer tersimpan',
      );
    }
  }

  Future<bool> _confirmDelete(BuildContext context, TransferModel t) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus transfer?'),
        content: Text(
          'Rp${_currencyFormat.format(t.amount)}\n'
          'Tindakan ini mengembalikan saldo kedua dompet ke kondisi '
          'sebelum transfer.',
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

  void _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    TransferModel transfer,
  ) {
    ref.read(transferListProvider.notifier).delete(transfer.uuid);
    _showToast(
      context,
      'Transfer dihapus',
      isError: true,
      actionLabel: 'Urungkan',
      onAction: () {
        ref.read(transferListProvider.notifier).restore(transfer);
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final transfersAsync = ref.watch(transferListProvider);
    final walletsAsync = ref.watch(walletListProvider);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;

    final walletNames = <String, String>{};
    for (final wallet in walletsAsync.valueOrNull ?? const []) {
      walletNames[wallet.uuid] = wallet.name;
    }
    final activeCount = (walletsAsync.valueOrNull ?? const [])
        .where((w) => !w.isArchived)
        .length;

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Transfer'),
            Text(
              'Pindah antar-dompet, total saldo tidak berubah',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: transfersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(transferListProvider),
        ),
        data: (transfers) {
          if (transfers.isEmpty) {
            return _EmptyState(
              activeWalletCount: activeCount,
              onCreate: () => _openForm(context),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: transfers.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final t = transfers[index];
              final fromName =
                  walletNames[t.fromWalletUuid] ?? 'Dompet terhapus';
              final toName = walletNames[t.toWalletUuid] ?? 'Dompet terhapus';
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
                  child: const Icon(Icons.delete_outline, color: Colors.white),
                ),
                confirmDismiss: (_) => _confirmDelete(context, t),
                onDismissed: (_) => _deleteWithUndo(context, ref, t),
                child: _TransferTile(
                  transfer: t,
                  fromName: fromName,
                  toName: toName,
                  isVisible: isVisible,
                  currencyFormat: _currencyFormat,
                  localeReady: localeReady,
                  onTap: () => _openForm(context, existingTransfer: t),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.swap_horiz_rounded),
        label: const Text('Transfer'),
      ),
    );
  }
}

class _TransferTile extends StatelessWidget {
  const _TransferTile({
    required this.transfer,
    required this.fromName,
    required this.toName,
    required this.isVisible,
    required this.currencyFormat,
    required this.localeReady,
    required this.onTap,
  });

  final TransferModel transfer;
  final String fromName;
  final String toName;
  final bool isVisible;
  final NumberFormat currencyFormat;
  final bool localeReady;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                  color: theme.colorScheme.tertiaryContainer.withValues(
                    alpha: 0.6,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.swap_horiz_rounded,
                  size: 22,
                  color: theme.colorScheme.tertiary,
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
                            '$fromName → $toName',
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        formatIdDate(
                          transfer.date,
                          'd MMM yyyy',
                          ready: localeReady,
                        ),
                        if (transfer.note != null && transfer.note!.isNotEmpty)
                          transfer.note!,
                      ].join(' • '),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isVisible
                          ? 'Rp${currencyFormat.format(transfer.amount)}'
                          : 'Rp ******',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.tertiary,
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

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.activeWalletCount, required this.onCreate});

  final int activeWalletCount;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canTransfer = activeWalletCount >= 2;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiaryContainer.withValues(
                  alpha: 0.6,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.swap_horiz_rounded,
                size: 48,
                color: theme.colorScheme.tertiary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              canTransfer ? 'Belum ada transfer' : 'Butuh minimal 2 dompet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              canTransfer
                  ? 'Pindahkan uang antar-dompet tanpa mengubah total saldo 👇'
                  : 'Buat dompet kedua dulu untuk mulai mentransfer 👇',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: canTransfer
                  ? onCreate
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const WalletFormPage()),
                    ),
              icon: Icon(
                canTransfer ? Icons.swap_horiz_rounded : Icons.add_rounded,
              ),
              label: Text(canTransfer ? 'Buat transfer' : 'Buat dompet'),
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
              'Gagal memuat transfer',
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
