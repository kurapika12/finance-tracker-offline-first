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
import '../../data/models/debt_record_model.dart';
import '../../domain/debt_validation.dart';
import '../providers/debt_list_provider.dart';

/// Form tambah/edit catatan utang/piutang.
class DebtFormPage extends ConsumerStatefulWidget {
  const DebtFormPage({super.key, required this.type, this.existing});

  /// Jenis catatan untuk tambah baru; saat edit diambil dari `existing`.
  final DebtType type;
  final DebtRecord? existing;

  @override
  ConsumerState<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends ConsumerState<DebtFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _personController;
  late final TextEditingController _noteController;
  late DebtRecordMode _mode;
  String? _walletUuid;
  late DateTime _borrowedAt;
  DateTime? _dueAt;
  bool _submitting = false;
  String? _formError;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  bool get _isEditing => widget.existing != null;
  DebtType get _type => widget.existing?.type ?? widget.type;
  bool get _isDebt => _type == DebtType.debt;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _amountController = TextEditingController(
      text: existing == null
          ? ''
          : _currencyFormat.format(existing.initialAmount),
    );
    _personController = TextEditingController(text: existing?.personName ?? '');
    _noteController = TextEditingController(text: existing?.note ?? '');
    _mode = existing?.mode ?? DebtRecordMode.linkedWallet;
    _walletUuid = existing?.walletUuid;
    _borrowedAt = existing?.borrowedAt ?? DateTime.now();
    _dueAt = existing?.dueAt;
    // Bangun ulang form tiap ketikan agar peringatan saldo ikut berubah.
    _amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _personController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickBorrowedAt() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _borrowedAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _borrowedAt = picked);
  }

  Future<void> _pickDueAt() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 10, now.month, now.day),
    );
    if (picked != null) setState(() => _dueAt = picked);
  }

  void _clearDueAt() => setState(() => _dueAt = null);

  /// Dompet yang boleh dipilih: dompet aktif + dompet arsip milik catatan
  /// yang sedang diedit (agar referensi lama tetap terlihat).
  List<WalletModel> _selectableWallets(List<WalletModel> all) {
    return all
        .where((w) => !w.isArchived || w.uuid == _walletUuid)
        .toList(growable: false);
  }

  /// Peringatan non-blocking bila saldo dompet tujuan diproyeksikan negatif.
  /// Aplikasi tidak memblokir saldo negatif (lihat ADR-007). Utang (debt)
  /// menambah saldo sehingga tidak perlu peringatan.
  String? _negativeWarning(List<WalletBalance> balances, double amount) {
    if (_isDebt || _mode != DebtRecordMode.linkedWallet) return null;
    final uuid = _walletUuid;
    if (uuid == null || amount <= 0) return null;
    for (final item in balances) {
      if (item.wallet.uuid != uuid) continue;
      var projected = item.balance - amount;
      // Saat edit ke dompet yang sama, dampak lama dibalik dulu agar tidak
      // terpotong dua kali.
      final existing = widget.existing;
      if (existing != null &&
          existing.mode == DebtRecordMode.linkedWallet &&
          existing.walletUuid == uuid) {
        projected += existing.initialAmount;
      }
      if (projected < 0) {
        return 'Saldo ${item.wallet.name} akan menjadi '
            'Rp${_currencyFormat.format(projected)}';
      }
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    final amount = parseDebtAmount(_amountController.text);
    final walletsAsync = ref.read(walletListProvider);
    final wallets = _selectableWallets(
      walletsAsync.valueOrNull ?? const <WalletModel>[],
    );

    final result = validateDebtRecord(
      availableWallets: wallets,
      mode: _mode,
      personName: _personController.text,
      amount: amount,
      walletUuid: _walletUuid,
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
      final personName = _personController.text.trim();
      final walletUuid = _mode == DebtRecordMode.linkedWallet
          ? result.wallet!.uuid
          : null;
      if (_isEditing) {
        final updated = widget.existing!
          ..personName = personName
          ..initialAmount = amount!
          ..borrowedAt = _borrowedAt
          ..dueAt = _dueAt
          ..note = noteText.isEmpty ? null : noteText
          ..mode = _mode
          ..walletUuid = walletUuid
          ..updatedAt = now;
        await ref.read(debtListProvider.notifier).updateDebt(updated);
      } else {
        final record = DebtRecord()
          ..uuid = const Uuid().v4()
          ..type = _type
          ..personName = personName
          ..initialAmount = amount!
          ..borrowedAt = _borrowedAt
          ..dueAt = _dueAt
          ..note = noteText.isEmpty ? null : noteText
          ..mode = _mode
          ..walletUuid = walletUuid
          ..isArchived = false
          ..createdAt = now
          ..updatedAt = now;
        await ref.read(debtListProvider.notifier).add(record);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan catatan: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;
    final walletsAsync = ref.watch(walletListProvider);
    final balancesAsync = ref.watch(walletBalancesProvider);
    final wallets = _selectableWallets(
      walletsAsync.valueOrNull ?? const <WalletModel>[],
    );
    // Saat edit, dompet arsip yang menaungi catatan tetap ikut disertakan.
    final selectable = wallets;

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
                              ? 'Edit ${_isDebt ? 'Utang' : 'Piutang'}'
                              : 'Catat ${_isDebt ? 'Utang' : 'Piutang'}',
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
                data: (_) {
                  if (_mode == DebtRecordMode.linkedWallet &&
                      selectable.isEmpty) {
                    return _NeedWalletBox(
                      onUseUnlinked: () => setState(() {
                        _mode = DebtRecordMode.unlinkedWallet;
                        _walletUuid = null;
                        _formError = null;
                      }),
                    );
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
                                    parseDebtAmount(v ?? '') == null
                                    ? 'Jumlah tidak valid'
                                    : null,
                              ),
                              const Divider(height: 24),
                              const _Label('Nama orang'),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _personController,
                                textCapitalization: TextCapitalization.words,
                                decoration: InputDecoration(
                                  hintText: _isDebt
                                      ? 'Dari siapa kamu meminjam?'
                                      : 'Siapa yang meminjam darimu?',
                                  prefixIcon: const Icon(Icons.person_outline),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  filled: true,
                                  fillColor: theme.colorScheme.surface,
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Nama orang wajib diisi'
                                    : null,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _Label('Mode pencatatan'),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _ModeChip(
                                      label: 'Terhubung dompet',
                                      icon:
                                          Icons.account_balance_wallet_outlined,
                                      selected:
                                          _mode == DebtRecordMode.linkedWallet,
                                      onTap: selectable.isEmpty
                                          ? null
                                          : () => setState(() {
                                              _mode =
                                                  DebtRecordMode.linkedWallet;
                                              _formError = null;
                                            }),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _ModeChip(
                                      label: 'Tanpa dompet',
                                      icon: Icons.notes_rounded,
                                      selected:
                                          _mode ==
                                          DebtRecordMode.unlinkedWallet,
                                      onTap: () => setState(() {
                                        _mode = DebtRecordMode.unlinkedWallet;
                                        _walletUuid = null;
                                        _formError = null;
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _isDebt
                                    ? 'Dompet penerima menambah saldo sebesar '
                                          'nominal pinjaman.'
                                    : 'Dompet sumber berkurang sebesar nominal '
                                          'yang dipinjamkan.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (_mode == DebtRecordMode.linkedWallet) ...[
                                const SizedBox(height: 12),
                                _WalletPicker(
                                  label: walletLabelFor(_type),
                                  wallets: selectable,
                                  selectedUuid: _walletUuid,
                                  balances:
                                      balancesAsync.valueOrNull ??
                                      const <WalletBalance>[],
                                  errorText:
                                      _formError != null && _walletUuid == null
                                      ? 'Pilih dompet'
                                      : null,
                                  onChanged: (uuid) => setState(() {
                                    _walletUuid = uuid;
                                    _formError = null;
                                  }),
                                ),
                              ],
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
                                onTap: _pickBorrowedAt,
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
                                        Icons.event_rounded,
                                        size: 18,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Dipinjam '
                                          '${formatIdDate(_borrowedAt, 'EEEE, d MMM yyyy', ready: localeReady)}',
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
                              const SizedBox(height: 10),
                              InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: _pickDueAt,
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
                                        Icons.schedule_rounded,
                                        size: 18,
                                        color: _dueAt == null
                                            ? theme.colorScheme.onSurfaceVariant
                                            : Colors.orange.shade800,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _dueAt == null
                                              ? 'Jatuh tempo (opsional)'
                                              : 'Jatuh tempo '
                                                    '${formatIdDate(_dueAt!, 'd MMM yyyy', ready: localeReady)}',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: _dueAt == null
                                                    ? theme
                                                          .colorScheme
                                                          .onSurfaceVariant
                                                    : null,
                                              ),
                                        ),
                                      ),
                                      if (_dueAt != null)
                                        GestureDetector(
                                          onTap: _clearDueAt,
                                          child: Icon(
                                            Icons.close_rounded,
                                            size: 18,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        )
                                      else
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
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
                                  parseDebtAmount(_amountController.text) ?? 0;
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
                                            : Icons.edit_rounded,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _isEditing
                                            ? 'Simpan Perubahan'
                                            : _isDebt
                                            ? 'Simpan Utang'
                                            : 'Simpan Piutang',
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

class _ModeChip extends StatelessWidget {
  const _ModeChip({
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

class _NeedWalletBox extends StatelessWidget {
  const _NeedWalletBox({required this.onUseUnlinked});

  final VoidCallback onUseUnlinked;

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
            'Belum ada dompet aktif',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Buat satu dompet dulu untuk mode terhubung, atau pilih '
            '"Tanpa dompet" bila hanya ingin mencatat kewajiban.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const WalletFormPage()),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Buat dompet'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onUseUnlinked,
                child: const Text('Tanpa dompet'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
