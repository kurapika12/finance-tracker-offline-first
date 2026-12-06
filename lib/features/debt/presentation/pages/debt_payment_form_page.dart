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
import '../../data/models/debt_payment_model.dart';
import '../../data/models/debt_record_model.dart';
import '../../domain/debt_payment_validation.dart';
import '../../domain/debt_validation.dart';
import '../providers/debt_payment_list_provider.dart';
import '../widgets/debt_form_widgets.dart';

/// Form catat/edit pembayaran utang/piutang.
///
/// Mode pembayaran dipilih **independen** dari mode catatan awal (ADR-013):
/// bila berbeda, tampilkan info bahwa saldo dompet tidak mencerminkan seluruh
/// perpindahan uang.
class DebtPaymentFormPage extends ConsumerStatefulWidget {
  const DebtPaymentFormPage({super.key, required this.record, this.existing});

  final DebtRecord record;

  /// Diisi saat mengedit pembayaran yang sudah ada.
  final DebtPayment? existing;

  @override
  ConsumerState<DebtPaymentFormPage> createState() =>
      _DebtPaymentFormPageState();
}

class _DebtPaymentFormPageState extends ConsumerState<DebtPaymentFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late DebtPaymentMode _mode;
  String? _walletUuid;
  late DateTime _date;
  bool _submitting = false;
  String? _formError;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  bool get _isEditing => widget.existing != null;
  DebtRecord get _record => widget.record;
  bool get _isDebt => _record.type == DebtType.debt;
  bool get _recordLinked => _record.mode == DebtRecordMode.linkedWallet;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _amountController = TextEditingController(
      text: existing == null ? '' : _currencyFormat.format(existing.amount),
    );
    _noteController = TextEditingController(text: existing?.note ?? '');
    // Default mode mengikuti catatan awal, tapi tetap bisa diubah bebas.
    _mode =
        existing?.mode ??
        (_recordLinked
            ? DebtPaymentMode.linkedWallet
            : DebtPaymentMode.unlinkedWallet);
    _walletUuid =
        existing?.walletUuid ?? (_recordLinked ? _record.walletUuid : null);
    _date = existing?.date ?? DateTime.now();
    _amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  /// Σ pembayaran catatan ini **kecuali** yang sedang diedit — dasar hitung
  /// sisa nominal yang tersedia.
  double get _otherPaymentsTotal {
    final payments =
        ref.read(debtPaymentListProvider).valueOrNull ?? const <DebtPayment>[];
    var total = 0.0;
    for (final payment in payments) {
      if (payment.debtRecordUuid != _record.uuid) continue;
      if (_isEditing && payment.uuid == widget.existing!.uuid) continue;
      total += payment.amount;
    }
    return total;
  }

  /// Sisa nominal yang masih bisa dibayar lewat pembayaran ini.
  double get _availableRemaining => _record.initialAmount - _otherPaymentsTotal;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  List<WalletModel> _selectableWallets(List<WalletModel> all) {
    return all
        .where((w) => !w.isArchived || w.uuid == _walletUuid)
        .toList(growable: false);
  }

  /// Peringatan non-blocking bila saldo dompet sumber pembayaran utang akan
  /// menjadi negatif (ADR-007: saldo negatif tidak diblokir). Piutang masuk
  /// menambah saldo sehingga tidak perlu peringatan.
  String? _negativeWarning(List<WalletBalance> balances, double amount) {
    if (!_isDebt || _mode != DebtPaymentMode.linkedWallet) return null;
    final uuid = _walletUuid;
    if (uuid == null || amount <= 0) return null;
    for (final item in balances) {
      if (item.wallet.uuid != uuid) continue;
      var projected = item.balance;
      // Saldo kini sudah memuat dampak pembayaran lama; balikkan dulu bila
      // edit ke dompet & mode yang sama agar tidak terpotong dua kali.
      final existing = widget.existing;
      if (existing != null &&
          existing.mode == DebtPaymentMode.linkedWallet &&
          existing.walletUuid == uuid) {
        projected += existing.amount;
      }
      projected -= amount;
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

    final result = validateDebtPayment(
      availableWallets: wallets,
      mode: _mode,
      initialAmount: _record.initialAmount,
      otherPaymentsTotal: _otherPaymentsTotal,
      recordArchived: _record.isArchived,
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
      final walletUuid = _mode == DebtPaymentMode.linkedWallet
          ? result.wallet!.uuid
          : null;
      final existing = widget.existing;
      final payment = DebtPayment()
        ..uuid = existing?.uuid ?? const Uuid().v4()
        ..debtRecordUuid = _record.uuid
        ..amount = amount!
        ..date = _date
        ..mode = _mode
        ..walletUuid = walletUuid
        ..note = noteText.isEmpty ? null : noteText
        ..createdAt = existing?.createdAt ?? now
        ..updatedAt = now;
      final notifier = ref.read(debtPaymentListProvider.notifier);
      if (_isEditing) {
        await notifier.updatePayment(payment);
      } else {
        await notifier.add(payment);
      }
      if (mounted) Navigator.pop(context, 'saved');
    } catch (e) {
      if (mounted) {
        setState(() => _formError = '$e');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _delete() async {
    if (_submitting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus pembayaran?'),
        content: const Text(
          'Riwayat pembayaran ini dihapus permanen dan sisa nominal '
          'beserta saldo dompet akan disesuaikan kembali.',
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
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await ref
          .read(debtPaymentListProvider.notifier)
          .deletePayment(widget.existing!.uuid);
      if (mounted) Navigator.pop(context, 'deleted');
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _formError = '$e';
        });
      }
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
    final available = _availableRemaining;
    final modeDiffers =
        (_mode == DebtPaymentMode.linkedWallet) != _recordLinked;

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
                          _isEditing ? 'Edit Pembayaran' : 'Catat Pembayaran',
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
                error: (error, _) => Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'Gagal memuat dompet: $error',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
                data: (_) {
                  if (_mode == DebtPaymentMode.linkedWallet &&
                      wallets.isEmpty) {
                    return _NeedWalletBox(
                      onUseUnlinked: () => setState(() {
                        _mode = DebtPaymentMode.unlinkedWallet;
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
                        DebtCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  DebtFieldLabel('Nominal pembayaran'),
                                  const Spacer(),
                                  Text(
                                    'sisa '
                                    'Rp${_currencyFormat.format(available)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: available <= 0
                                          ? Colors.green.shade700
                                          : theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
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
                              Text(
                                'Nominal awal '
                                'Rp${_currencyFormat.format(_record.initialAmount)}'
                                ' · sisa sebelum pembayaran ini '
                                'Rp${_currencyFormat.format(available)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        DebtCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DebtFieldLabel('Mode pembayaran'),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: DebtModeChip(
                                      label: 'Terhubung dompet',
                                      icon:
                                          Icons.account_balance_wallet_outlined,
                                      selected:
                                          _mode == DebtPaymentMode.linkedWallet,
                                      onTap: wallets.isEmpty
                                          ? null
                                          : () => setState(() {
                                              _mode =
                                                  DebtPaymentMode.linkedWallet;
                                              _formError = null;
                                            }),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: DebtModeChip(
                                      label: 'Tanpa dompet',
                                      icon: Icons.notes_rounded,
                                      selected:
                                          _mode ==
                                          DebtPaymentMode.unlinkedWallet,
                                      onTap: () => setState(() {
                                        _mode = DebtPaymentMode.unlinkedWallet;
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
                                    ? 'Pembayaran utang terhubung mengurangi '
                                          'saldo dompet sumber.'
                                    : 'Pembayaran piutang terhubung menambah '
                                          'saldo dompet tujuan penerimaan.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (modeDiffers) ...[
                                const SizedBox(height: 10),
                                _ModeDiffersInfo(recordLinked: _recordLinked),
                              ],
                              if (_mode == DebtPaymentMode.linkedWallet) ...[
                                const SizedBox(height: 12),
                                DebtWalletPicker(
                                  label: paymentWalletLabelFor(_record.type),
                                  wallets: wallets,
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
                        DebtCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DebtFieldLabel('Detail'),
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
                                        Icons.event_rounded,
                                        size: 18,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Dibayar '
                                          '${formatIdDate(_date, 'EEEE, d MMM yyyy', ready: localeReady)}',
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
                                  hintText: 'Catatan pembayaran (opsional)…',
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
                                            : Icons.add_rounded,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _isEditing
                                            ? 'Simpan Perubahan'
                                            : 'Simpan Pembayaran',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        if (_isEditing) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 50,
                            child: OutlinedButton.icon(
                              onPressed: _submitting ? null : _delete,
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: Colors.red.shade600,
                              ),
                              label: Text(
                                'Hapus pembayaran',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.red.shade600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.red.shade400),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ],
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

/// Info bila mode pembayaran berbeda dari mode catatan awal.
class _ModeDiffersInfo extends StatelessWidget {
  const _ModeDiffersInfo({required this.recordLinked});

  final bool recordLinked;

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
              recordLinked
                  ? 'Catatan awal terhubung ke dompet, tetapi pembayaran ini '
                        'tanpa dompet — saldo dompet tidak ikut berubah. '
                        'Sisa catatan tetap tercatat.'
                  : 'Catatan awal tanpa dompet, tetapi pembayaran ini '
                        'terhubung ke dompet — saldo dompet berubah padahal '
                        'nominal awal tidak pernah masuk saldo.',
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
            '"Tanpa dompet" untuk mencatat pembayaran tanpa mengubah saldo.',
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
