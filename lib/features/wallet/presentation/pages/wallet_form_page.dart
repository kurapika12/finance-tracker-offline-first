import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../data/models/wallet_model.dart';
import '../providers/wallet_list_provider.dart';
import '../../../../core/utils/thousand_separator_formatter.dart';

/// Jenis dompet preset. Nama wallet bebas diubah pengguna.
const walletPresetLabels = <WalletType, String>{
  WalletType.cash: 'Tunai',
  WalletType.bank: 'Bank',
  WalletType.eWallet: 'E-Wallet',
  WalletType.savings: 'Tabungan',
  WalletType.other: 'Lainnya',
};

const walletTypeIcons = <WalletType, IconData>{
  WalletType.cash: Icons.payments_outlined,
  WalletType.bank: Icons.account_balance_outlined,
  WalletType.eWallet: Icons.account_balance_wallet_outlined,
  WalletType.savings: Icons.savings_outlined,
  WalletType.other: Icons.wallet_outlined,
};

class WalletFormPage extends ConsumerStatefulWidget {
  const WalletFormPage({super.key, this.existingWallet});

  final WalletModel? existingWallet;

  @override
  ConsumerState<WalletFormPage> createState() => _WalletFormPageState();
}

class _WalletFormPageState extends ConsumerState<WalletFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late WalletType _type;
  late bool _isDefault;
  bool _submitting = false;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  bool get _isEditing => widget.existingWallet != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingWallet;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _balanceController = TextEditingController(
      text: existing == null
          ? ''
          : _currencyFormat.format(existing.initialBalance),
    );
    _type = existing?.type ?? WalletType.cash;
    _isDefault = existing?.isDefault ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  /// Saldo awal boleh 0, tapi wajib diisi dan tidak boleh negatif.
  double? _parseInitialBalance() {
    final digitsOnly = _balanceController.text.replaceAll('.', '').trim();
    if (digitsOnly.isEmpty) return null;
    final parsed = double.tryParse(digitsOnly);
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  /// Mengisi nama otomatis dari preset hanya jika pengguna belum mengetik
  /// nama sendiri atau nama sebelumnya masih sama dengan preset lain.
  void _onTypeChanged(WalletType type) {
    if (_type == type) return;
    final currentName = _nameController.text.trim();
    final previousPresetName = walletPresetLabels[_type]!;
    final shouldAutoFill =
        currentName.isEmpty || currentName == previousPresetName;
    setState(() {
      _type = type;
      if (shouldAutoFill) {
        _nameController.text = walletPresetLabels[type]!;
      }
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    final balance = _parseInitialBalance();
    final name = _nameController.text.trim();
    if (balance == null || name.isEmpty) return;

    setState(() => _submitting = true);
    try {
      final now = DateTime.now();
      if (_isEditing) {
        final updated = widget.existingWallet!
          ..name = name
          ..type = _type
          ..initialBalance = balance
          ..isDefault = _isDefault
          ..updatedAt = now;
        await ref.read(walletListProvider.notifier).updateWallet(updated);
      } else {
        final wallet = WalletModel()
          ..uuid = const Uuid().v4()
          ..name = name
          ..type = _type
          ..initialBalance = balance
          ..isDefault = _isDefault
          ..isArchived = false
          ..createdAt = now
          ..updatedAt = now;
        await ref.read(walletListProvider.notifier).addWallet(wallet);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan dompet: $e'),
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
                          _isEditing ? 'Edit Dompet' : 'Tambah Dompet',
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
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Label('Nama dompet'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.sentences,
                            maxLength: 40,
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'Contoh: Dompet Harian',
                              prefixIcon: const Icon(Icons.edit_outlined),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              filled: true,
                              fillColor: theme
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Nama dompet wajib diisi'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          const _Label('Jenis dompet'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: WalletType.values.map((type) {
                              final active = _type == type;
                              final label = walletPresetLabels[type]!;
                              return FilterChip(
                                label: Text(label),
                                avatar: Icon(
                                  walletTypeIcons[type],
                                  size: 16,
                                  color: active
                                      ? theme.colorScheme.onPrimary
                                      : theme.colorScheme.primary,
                                ),
                                selected: active,
                                showCheckmark: false,
                                onSelected: (_) => _onTypeChanged(type),
                                selectedColor: theme.colorScheme.primary,
                                labelStyle: TextStyle(
                                  color: active
                                      ? theme.colorScheme.onPrimary
                                      : theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Bebas mengganti nama — preset hanya mengisi '
                            'nama awal.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Label('Saldo awal'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _balanceController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [ThousandSeparatorFormatter()],
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                            decoration: InputDecoration(
                              prefixText: 'Rp ',
                              prefixStyle: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                              hintText: '0',
                              hintStyle: TextStyle(
                                color: theme.colorScheme.outline,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              filled: true,
                              fillColor: theme
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                            ),
                            validator: (v) => _parseInitialBalance() == null
                                ? 'Saldo awal tidak valid (boleh 0)'
                                : null,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Saldo awal dicatat terpisah dan bukan pemasukan, '
                            'jadi tidak ikut ke laporan income.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Divider(height: 24),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Jadikan dompet default',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'Dipilih otomatis saat menambah transaksi. '
                              'Dompet pertama selalu jadi default.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            value: _isDefault,
                            onChanged: (v) => setState(() => _isDefault = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _submitting ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: Colors.white,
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
                                        : 'Simpan Dompet',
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
              ),
            ),
          ),
        ],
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
