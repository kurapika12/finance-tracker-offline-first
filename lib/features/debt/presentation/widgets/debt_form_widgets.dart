import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../wallet/data/models/wallet_model.dart';
import '../../../wallet/domain/wallet_balance.dart';

/// Kartu pembungkus field pada form utang/piutang & pembayaran.
class DebtCard extends StatelessWidget {
  const DebtCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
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
      child: child,
    );
  }
}

/// Label huruf besar di atas field.
class DebtFieldLabel extends StatelessWidget {
  const DebtFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text.toUpperCase(),
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );
  }
}

/// Chip pilihan mode (terhubung dompet / tanpa dompet).
class DebtModeChip extends StatelessWidget {
  const DebtModeChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: !enabled
                  ? theme.colorScheme.outline
                  : selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: !enabled
                      ? theme.colorScheme.outline
                      : selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dropdown pemilih dompet + saldo saat ini.
class DebtWalletPicker extends StatelessWidget {
  const DebtWalletPicker({
    super.key,
    required this.label,
    required this.wallets,
    required this.selectedUuid,
    required this.balances,
    required this.onChanged,
    this.errorText,
  });

  final String label;
  final List<WalletModel> wallets;
  final String? selectedUuid;
  final List<WalletBalance> balances;
  final ValueChanged<String?> onChanged;
  final String? errorText;

  double _balanceOf(String uuid) {
    for (final item in balances) {
      if (item.wallet.uuid == uuid) return item.balance;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = NumberFormat.decimalPattern('id_ID');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DebtFieldLabel(label),
        const SizedBox(height: 8),
        InputDecorator(
          decoration: InputDecoration(
            errorText: errorText,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            filled: true,
            fillColor: theme.colorScheme.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: selectedUuid,
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              items: wallets
                  .map(
                    (w) => DropdownMenuItem(
                      value: w.uuid,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              w.isArchived ? '${w.name} (arsip)' : w.name,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Rp${currency.format(_balanceOf(w.uuid))}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: _balanceOf(w.uuid) < 0
                                  ? Colors.red.shade600
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ),
        if (selectedUuid != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Saldo saat ini: Rp${currency.format(_balanceOf(selectedUuid!))}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
