import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/preferences/balance_visibility_provider.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../wallet/data/models/wallet_model.dart';
import '../../../wallet/presentation/providers/wallet_list_provider.dart';
import '../../data/models/debt_payment_model.dart';
import '../../data/models/debt_record_model.dart';
import '../../domain/debt_status.dart';
import '../providers/debt_list_provider.dart';
import '../providers/debt_payment_list_provider.dart';
import 'debt_form_page.dart';
import 'debt_payment_form_page.dart';

/// Detail satu catatan utang/piutang: informasi + pembayaran + edit + arsip.
class DebtDetailPage extends ConsumerWidget {
  const DebtDetailPage({super.key, required this.record});

  final DebtRecord record;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  Future<void> _edit(BuildContext context, DebtRecord current) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DebtFormPage(type: current.type, existing: current),
      ),
    );
    if (result == true && context.mounted) {
      showAppToast(
        context,
        'Catatan diperbarui',
        icon: Icons.check_circle_outline_rounded,
        accent: Colors.green.shade400,
        duration: const Duration(milliseconds: 1500),
      );
    }
  }

  Future<void> _openPaymentForm(
    BuildContext context,
    DebtRecord current, {
    DebtPayment? existing,
  }) async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            DebtPaymentFormPage(record: current, existing: existing),
      ),
    );
    if (result == null || !context.mounted) return;
    showAppToast(
      context,
      result == 'deleted' ? 'Pembayaran dihapus' : 'Pembayaran tersimpan',
      icon: Icons.check_circle_outline_rounded,
      accent: Colors.green.shade400,
      duration: const Duration(milliseconds: 1500),
    );
  }

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    DebtRecord current,
  ) async {
    if (!current.isArchived) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Arsipkan catatan?'),
          content: const Text(
            'Catatan disembunyikan dari daftar aktif. Histori dan dampak '
            'saldo tetap aman, dan bisa diaktifkan lagi kapan pun.',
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
      await ref
          .read(debtListProvider.notifier)
          .setArchived(current.uuid, archived: !current.isArchived);
      if (context.mounted) {
        showAppToast(
          context,
          current.isArchived ? 'Catatan diaktifkan' : 'Catatan diarsipkan',
          icon: Icons.check_circle_outline_rounded,
          accent: Colors.green.shade400,
          duration: const Duration(milliseconds: 1500),
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppToast(
          context,
          '$e',
          icon: Icons.error_outline_rounded,
          accent: Colors.red.shade400,
          duration: const Duration(milliseconds: 2000),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Pantau daftar agar tampilan selalu memakai data terbaru setelah edit.
    final recordsAsync = ref.watch(debtListProvider);
    final current =
        recordsAsync.valueOrNull
            ?.where((r) => r.uuid == record.uuid)
            .firstOrNull ??
        record;
    final paymentsAsync = ref.watch(debtPaymentListProvider);
    final walletsAsync = ref.watch(walletListProvider);
    final isVisible = ref.watch(balanceVisibilityProvider).valueOrNull ?? true;
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;

    final payments =
        paymentsAsync.valueOrNull?.where(
          (p) => p.debtRecordUuid == current.uuid,
        ) ??
        const <DebtPayment>[];
    var paid = 0.0;
    for (final payment in payments) {
      paid += payment.amount;
    }

    final isDebt = current.type == DebtType.debt;
    final status = computeDebtStatus(
      initialAmount: current.initialAmount,
      paidAmount: paid,
    );
    final remaining = debtRemainingAmount(
      initialAmount: current.initialAmount,
      paidAmount: paid,
    );
    final canEditRecord = canEditDebt(paidAmount: paid);
    // Pembayaran baru hanya untuk catatan aktif yang belum lunas.
    final canPay = !current.isArchived && remaining > 0;
    final accent = isDebt ? Colors.orange.shade800 : theme.colorScheme.primary;

    String walletName = '—';
    if (current.mode == DebtRecordMode.unlinkedWallet) {
      walletName = 'Tanpa dompet';
    } else {
      for (final wallet in walletsAsync.valueOrNull ?? const []) {
        if (wallet.uuid == current.walletUuid) {
          walletName = wallet.isArchived
              ? '${wallet.name} (arsip)'
              : wallet.name;
          break;
        }
      }
      if (walletName == '—') walletName = 'Dompet terhapus';
    }

    final wallets = walletsAsync.valueOrNull ?? const [];
    // Ada pembayaran dengan mode berbeda dari catatan awal → tampilkan info.
    final hasModeMismatch = payments.any(
      (p) =>
          (p.mode == DebtPaymentMode.linkedWallet) !=
          (current.mode == DebtRecordMode.linkedWallet),
    );

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(isDebt ? 'Detail Utang' : 'Detail Piutang'),
        actions: [
          IconButton(
            tooltip: current.isArchived ? 'Aktifkan' : 'Arsipkan',
            onPressed: () => _toggleArchive(context, ref, current),
            icon: Icon(
              current.isArchived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isDebt ? 'UTANG' : 'PIUTANG',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    const Spacer(),
                    _DetailStatusChip(status: status),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  current.personName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isVisible
                      ? 'Rp${_currencyFormat.format(remaining)}'
                      : 'Rp ******',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: accent,
                  ),
                ),
                Text(
                  'sisa dari Rp${_currencyFormat.format(current.initialAmount)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _InfoCard(
            rows: [
              _InfoRow(
                icon: Icons.payments_outlined,
                label: 'Nominal awal',
                value: 'Rp${_currencyFormat.format(current.initialAmount)}',
              ),
              _InfoRow(
                icon: Icons.savings_outlined,
                label: 'Sudah dibayar',
                value: 'Rp${_currencyFormat.format(paid)}',
              ),
              _InfoRow(
                icon: Icons.savings_outlined,
                label: 'Sisa nominal',
                value: 'Rp${_currencyFormat.format(remaining)}',
              ),
              _InfoRow(
                icon: Icons.flag_outlined,
                label: 'Status',
                value: status.label,
              ),
              _InfoRow(
                icon: Icons.event_rounded,
                label: 'Tanggal pinjam',
                value: formatIdDate(
                  current.borrowedAt,
                  'EEEE, d MMM yyyy',
                  ready: localeReady,
                ),
              ),
              _InfoRow(
                icon: Icons.schedule_rounded,
                label: 'Jatuh tempo',
                value: current.dueAt == null
                    ? 'Tidak ada'
                    : formatIdDate(
                        current.dueAt!,
                        'd MMM yyyy',
                        ready: localeReady,
                      ),
              ),
              _InfoRow(
                icon: Icons.account_balance_wallet_outlined,
                label: current.mode == DebtRecordMode.unlinkedWallet
                    ? 'Mode'
                    : (isDebt ? 'Dompet penerima' : 'Dompet sumber'),
                value: current.mode == DebtRecordMode.unlinkedWallet
                    ? 'Tanpa dompet'
                    : walletName,
              ),
              _InfoRow(
                icon: Icons.notes_outlined,
                label: 'Catatan',
                value: (current.note == null || current.note!.isEmpty)
                    ? '—'
                    : current.note!,
              ),
              if (current.isArchived)
                _InfoRow(
                  icon: Icons.inventory_2_outlined,
                  label: 'Arsip',
                  value: 'Diarsipkan',
                ),
              _InfoRow(
                icon: Icons.access_time_rounded,
                label: 'Dibuat',
                value: formatIdDate(
                  current.createdAt,
                  'd MMM yyyy, HH:mm',
                  ready: localeReady,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: canEditRecord ? () => _edit(context, current) : null,
              icon: const Icon(Icons.edit_rounded, size: 20),
              label: const Text(
                'Edit catatan',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          if (!canEditRecord)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Catatan sudah memiliki pembayaran dan tidak bisa diedit.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () => _toggleArchive(context, ref, current),
              icon: Icon(
                current.isArchived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
                size: 20,
              ),
              label: Text(
                current.isArchived ? 'Aktifkan kembali' : 'Arsipkan',
                style: const TextStyle(fontSize: 15),
              ),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Riwayat Pembayaran',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${payments.length}x',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasModeMismatch)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ModeMismatchInfo(recordMode: current.mode),
            ),
          if (payments.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 28,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    current.isArchived
                        ? 'Tidak ada riwayat pembayaran'
                        : 'Belum ada pembayaran — sisa '
                              'Rp${_currencyFormat.format(remaining)}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          else
            ...payments.map(
              (payment) => _PaymentTile(
                payment: payment,
                wallets: wallets,
                recordType: current.type,
                onTap: current.isArchived
                    ? null
                    : () =>
                          _openPaymentForm(context, current, existing: payment),
              ),
            ),
          if (canPay) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: () => _openPaymentForm(context, current),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text(
                  'Catat pembayaran',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ] else if (!current.isArchived && remaining <= 0) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.green.shade700.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.green.shade700.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: Colors.green.shade700,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Seluruh nominal sudah dibayar',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Info bila ada pembayaran dengan mode berbeda dari mode catatan awal.
class _ModeMismatchInfo extends StatelessWidget {
  const _ModeMismatchInfo({required this.recordMode});

  final DebtRecordMode recordMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: theme.colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              recordMode == DebtRecordMode.linkedWallet
                  ? 'Ada pembayaran tanpa dompet pada catatan terhubung — '
                        'saldo dompet tidak mencerminkan seluruh perpindahan '
                        'uang.'
                  : 'Ada pembayaran terhubung dompet pada catatan tanpa '
                        'dompet — saldo dompet berubah padahal nominal awal '
                        'tidak pernah masuk saldo.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu baris riwayat pembayaran (ketuk untuk edit/hapus).
class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.payment,
    required this.wallets,
    required this.recordType,
    required this.onTap,
  });

  final DebtPayment payment;
  final List<WalletModel> wallets;
  final DebtType recordType;
  final VoidCallback? onTap;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');
  static final _dateFormat = DateFormat('d MMM yyyy');

  String get _walletLabel {
    if (payment.mode == DebtPaymentMode.unlinkedWallet) return 'Tanpa dompet';
    for (final wallet in wallets) {
      if (wallet.uuid == payment.walletUuid) {
        return wallet.isArchived ? '${wallet.name} (arsip)' : wallet.name;
      }
    }
    return 'Dompet terhapus';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDebt = recordType == DebtType.debt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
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
                    color:
                        (isDebt
                                ? Colors.orange.shade800
                                : theme.colorScheme.primary)
                            .withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    payment.mode == DebtPaymentMode.linkedWallet
                        ? Icons.account_balance_wallet_outlined
                        : Icons.receipt_long_outlined,
                    size: 18,
                    color: isDebt
                        ? Colors.orange.shade800
                        : theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rp${_currencyFormat.format(payment.amount)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_dateFormat.format(payment.date)} · $_walletLabel',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (payment.note != null && payment.note!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          payment.note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension on DebtStatus {
  String get label => switch (this) {
    DebtStatus.belumDibayar => 'Belum Dibayar',
    DebtStatus.sebagian => 'Sebagian',
    DebtStatus.lunas => 'Lunas',
  };
}

class _DetailStatusChip extends StatelessWidget {
  const _DetailStatusChip({required this.status});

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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});

  final List<_InfoRow> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(children: rows),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
