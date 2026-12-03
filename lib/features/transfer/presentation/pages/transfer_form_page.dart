import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../../core/utils/thousand_separator_formatter.dart';
import '../../../wallet/data/models/wallet_model.dart';
import '../../../wallet/domain/wallet_balance.dart';
import '../../../wallet/presentation/pages/wallet_form_page.dart';
import '../../../wallet/presentation/providers/wallet_balances_provider.dart';
import '../../../wallet/presentation/providers/wallet_list_provider.dart';
import '../../data/models/transfer_model.dart';
import '../../domain/transfer_validation.dart';
import '../providers/transfer_list_provider.dart';

/// Form tambah/edit transfer antar-dompet.
class TransferFormPage extends ConsumerStatefulWidget {
  const TransferFormPage({super.key, this.existingTransfer});

  final TransferModel? existingTransfer;

  @override
  ConsumerState<TransferFormPage> createState() => _TransferFormPageState();
}

class _TransferFormPageState extends ConsumerState<TransferFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  String? _fromWalletUuid;
  String? _toWalletUuid;
  late DateTime _selectedDate;
  bool _submitting = false;
  String? _formError;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  bool get _isEditing => widget.existingTransfer != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransfer;
    _amountController = TextEditingController(
      text: existing == null ? '' : _currencyFormat.format(existing.amount),
    );
    _noteController = TextEditingController(text: existing?.note ?? '');
    _fromWalletUuid = existing?.fromWalletUuid;
    _toWalletUuid = existing?.toWalletUuid;
    _selectedDate = existing?.date ?? DateTime.now();
    // Bangun ulang form tiap ketikan agar peringatan saldo ikut berubah.
    _amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _swapWallets() {
    setState(() {
      final temp = _fromWalletUuid;
      _fromWalletUuid = _toWalletUuid;
      _toWalletUuid = temp;
      _formError = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  /// Dompet yang boleh dipilih: dompet aktif + dompet arsip milik transfer
  /// yang sedang diedit (agar sumber/tujuan lama tetap terlihat).
  List<WalletModel> _selectableWallets(List<WalletModel> all) {
    return all
        .where(
          (w) =>
              !w.isArchived ||
              w.uuid == _fromWalletUuid ||
              w.uuid == _toWalletUuid,
        )
        .toList(growable: false);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    final amount = parseTransferAmount(_amountController.text);
    final walletsAsync = ref.read(walletListProvider);
    final wallets = _selectableWallets(
      walletsAsync.valueOrNull ?? const <WalletModel>[],
    );

    final result = validateTransfer(
      availableWallets: wallets,
      fromWalletUuid: _fromWalletUuid,
      toWalletUuid: _toWalletUuid,
      amount: amount,
    );
    if (!result.isValid) {
      setState(() => _formError = result.error);
      return;
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });
    try {
      final now = DateTime.now();
      final noteText = _noteController.text.trim();
      if (_isEditing) {
        final updated = widget.existingTransfer!
          ..fromWalletUuid = result.fromWallet!.uuid
          ..toWalletUuid = result.toWallet!.uuid
          ..amount = amount!
          ..date = _selectedDate
          ..note = noteText.isEmpty ? null : noteText
          ..updatedAt = now;
        await ref.read(transferListProvider.notifier).updateTransfer(updated);
      } else {
        final transfer = TransferModel()
          ..uuid = const Uuid().v4()
          ..fromWalletUuid = result.fromWallet!.uuid
          ..toWalletUuid = result.toWallet!.uuid
          ..amount = amount!
          ..date = _selectedDate
          ..note = noteText.isEmpty ? null : noteText
          ..createdAt = now
          ..updatedAt = now;
        await ref.read(transferListProvider.notifier).add(transfer);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan transfer: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Peringatan non-blocking bila saldo asal diproyeksikan menjadi negatif.
  /// Aplikasi tidak memblokir saldo negatif (lihat ADR-007).
  String? _negativeWarning(List<WalletBalance> balances, double amount) {
    final uuid = _fromWalletUuid;
    if (uuid == null || amount <= 0) return null;
    for (final item in balances) {
      if (item.wallet.uuid != uuid) continue;
      final projected = item.balance - amount;
      if (projected < 0) {
        return 'Saldo ${item.wallet.name} akan menjadi '
            'Rp${_currencyFormat.format(projected)}';
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;
    final walletsAsync = ref.watch(walletListProvider);
    final balancesAsync = ref.watch(walletBalancesProvider);

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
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
                children: [
                  GestureDetector(
                    onTap: () => Navigator.maybePop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'DuitKu',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isEditing
                              ? 'Edit Transfer'
                              : 'Transfer Antar Dompet',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              child: walletsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => _ErrorBox(message: '$error'),
                data: (all) {
                  final wallets = _selectableWallets(all);
                  if (wallets.length < 2) {
                    return const _NeedTwoWalletsBox();
                  }
                  return Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _Label('Nominal'),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _amountController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [ThousandSeparatorFormatter()],
                                autofocus: !_isEditing,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary,
                                ),
                                decoration: InputDecoration(
                                  prefixText: 'Rp ',
                                  prefixStyle: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: theme.colorScheme.primary,
                                      ),
                                  hintText: '0',
                                  hintStyle: TextStyle(
                                    color: theme.colorScheme.outline,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                validator: (v) =>
                                    parseTransferAmount(v ?? '') == null
                                    ? 'Jumlah tidak valid'
                                    : null,
                              ),
                              const Divider(height: 24),
                              _WalletPicker(
                                label: 'Dari',
                                wallets: wallets,
                                selectedUuid: _fromWalletUuid,
                                errorText:
                                    _formError != null &&
                                        _fromWalletUuid == null
                                    ? 'Pilih dompet asal'
                                    : null,
                                onChanged: (uuid) => setState(() {
                                  _fromWalletUuid = uuid;
                                  _formError = null;
                                }),
                              ),
                              const SizedBox(height: 10),
                              Center(
                                child: IconButton.filledTonal(
                                  onPressed: _swapWallets,
                                  tooltip: 'Tukar dompet',
                                  icon: const Icon(Icons.swap_vert_rounded),
                                ),
                              ),
                              const SizedBox(height: 10),
                              _WalletPicker(
                                label: 'Ke',
                                wallets: wallets,
                                selectedUuid: _toWalletUuid,
                                errorText:
                                    _formError != null && _toWalletUuid == null
                                    ? 'Pilih dompet tujuan'
                                    : null,
                                onChanged: (uuid) => setState(() {
                                  _toWalletUuid = uuid;
                                  _formError = null;
                                }),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _Label('Detail'),
                              const SizedBox(height: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: _pickDate,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 13,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.calendar_today_rounded,
                                        size: 18,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          formatIdDate(
                                            _selectedDate,
                                            'EEEE, d MMM yyyy',
                                            ready: localeReady,
                                          ),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _noteController,
                                maxLines: 2,
                                decoration: InputDecoration(
                                  hintText: 'Catatan (opsional)…',
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.only(bottom: 24),
                                    child: Icon(Icons.note_outlined),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  filled: true,
                                  fillColor: theme.colorScheme.surface,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_formError != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.errorContainer
                                  .withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              _formError!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        if (balancesAsync.valueOrNull != null) ...[
                          Builder(
                            builder: (context) {
                              final amount =
                                  parseTransferAmount(_amountController.text) ??
                                  0;
                              final warning = _negativeWarning(
                                balancesAsync.requireValue,
                                amount,
                              );
                              if (warning == null) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 16,
                                      color: Colors.orange.shade800,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        warning,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: Colors.orange.shade800,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 54,
                          child: FilledButton(
                            onPressed: _submitting ? null : _submit,
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        _isEditing
                                            ? Icons.check_rounded
                                            : Icons.swap_horiz_rounded,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _isEditing
                                            ? 'Simpan Perubahan'
                                            : 'Simpan Transfer',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletPicker extends StatelessWidget {
  const _WalletPicker({
    required this.label,
    required this.wallets,
    required this.selectedUuid,
    required this.onChanged,
    this.errorText,
  });

  final String label;
  final List<WalletModel> wallets;
  final String? selectedUuid;
  final ValueChanged<String?> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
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
                          Icon(
                            walletTypeIcons[w.type] ?? Icons.wallet_outlined,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              w.isArchived ? '${w.name} (arsip)' : w.name,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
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
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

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

class _Label extends StatelessWidget {
  const _Label(this.text);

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

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        'Gagal memuat dompet: $message',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
    );
  }
}

class _NeedTwoWalletsBox extends StatelessWidget {
  const _NeedTwoWalletsBox();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Butuh minimal 2 dompet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Transfer memindahkan uang antar-dompet, jadi siapkan dulu '
            'minimal dua dompet aktif.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WalletFormPage()),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Buat dompet'),
          ),
        ],
      ),
    );
  }
}
