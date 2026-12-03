import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../data/models/transaction_model.dart';
import '../providers/transaction_list_provider.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../../core/utils/thousand_separator_formatter.dart';
import '../../../wallet/data/models/wallet_model.dart';
import '../../../wallet/presentation/pages/wallet_form_page.dart';
import '../../../wallet/presentation/providers/wallet_list_provider.dart';

class AddTransactionPage extends ConsumerStatefulWidget {
  final TransactionModel? existingTransaction;

  const AddTransactionPage({super.key, this.existingTransaction});

  @override
  ConsumerState<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends ConsumerState<AddTransactionPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late final TextEditingController _customCategoryController;
  late TransactionType _type;
  late DateTime _selectedDate;
  String? _category;
  String? _walletUuid;
  bool _submitting = false;

  static final _currencyFormat = NumberFormat.decimalPattern('id_ID');

  static const _incomeCategories = [
    'Gaji',
    'Bonus',
    'Bisnis',
    'Hadiah',
    'Lainnya',
  ];
  static const _expenseCategories = [
    'Makanan',
    'Transportasi',
    'Belanja',
    'Tagihan',
    'Kesehatan',
    'Pendidikan',
    'Hiburan',
    'Lainnya',
  ];

  static const _categoryIcons = {
    'gaji': Icons.work_rounded,
    'bonus': Icons.card_giftcard_rounded,
    'bisnis': Icons.business_center_rounded,
    'hadiah': Icons.redeem_rounded,
    'makanan': Icons.restaurant_rounded,
    'makan': Icons.restaurant_rounded,
    'transportasi': Icons.directions_car_rounded,
    'belanja': Icons.shopping_bag_rounded,
    'tagihan': Icons.receipt_long_rounded,
    'kesehatan': Icons.favorite_rounded,
    'pendidikan': Icons.school_rounded,
    'hiburan': Icons.movie_rounded,
    'lainnya': Icons.category_rounded,
  };

  IconData _iconFor(String category) =>
      _categoryIcons[category.toLowerCase()] ?? Icons.category_rounded;

  bool get _isEditing => widget.existingTransaction != null;
  List<String> get _availableCategories =>
      _type == TransactionType.income ? _incomeCategories : _expenseCategories;
  bool get _isCustomCategory => _category == 'Lainnya';
  bool get _isIncome => _type == TransactionType.income;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransaction;
    _amountController = TextEditingController(
      text: existing != null ? _currencyFormat.format(existing.amount) : '',
    );
    _noteController = TextEditingController(text: existing?.note ?? '');
    _customCategoryController = TextEditingController();
    _type = existing?.type ?? TransactionType.expense;
    _selectedDate = existing?.date ?? DateTime.now();
    _walletUuid = existing?.walletUuid;
    final categories = _type == TransactionType.income
        ? _incomeCategories
        : _expenseCategories;
    if (existing != null && categories.contains(existing.category)) {
      _category = existing.category;
    } else if (existing != null && existing.category.isNotEmpty) {
      _category = 'Lainnya';
      _customCategoryController.text = existing.category;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  double? _parseAmount() {
    final digitsOnly = _amountController.text.replaceAll('.', '').trim();
    if (digitsOnly.isEmpty) return null;
    final parsed = double.tryParse(digitsOnly);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  String? _effectiveCategory() {
    if (_category == null) return null;
    if (_isCustomCategory) {
      final custom = _customCategoryController.text.trim();
      return custom.isEmpty ? null : custom;
    }
    return _category;
  }

  void _onTypeChanged(TransactionType type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      if (_category != null && !_availableCategories.contains(_category)) {
        _category = null;
        _customCategoryController.clear();
      }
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

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    final amount = _parseAmount();
    final category = _effectiveCategory();
    if (amount == null || category == null) return;

    // Setiap transaksi wajib punya dompet. Pilih default bila belum dipilih.
    final walletsAsync = ref.read(activeWalletsProvider);
    final wallets = walletsAsync.valueOrNull ?? const <WalletModel>[];
    if (wallets.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Buat dompet dulu sebelum menambah transaksi'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    final walletUuid = _walletUuid ?? _defaultWalletUuid(wallets);
    if (walletUuid == null) return;

    setState(() => _submitting = true);
    try {
      final noteText = _noteController.text.trim();
      final now = DateTime.now();

      if (_isEditing) {
        final updated = widget.existingTransaction!
          ..type = _type
          ..amount = amount
          ..category = category
          ..walletUuid = walletUuid
          ..note = noteText.isEmpty ? null : noteText
          ..date = _selectedDate
          ..updatedAt = now;
        await ref
            .read(transactionListProvider.notifier)
            .updateTransaction(updated);
      } else {
        final transaction = TransactionModel()
          ..uuid = const Uuid().v4()
          ..type = _type
          ..amount = amount
          ..category = category
          ..walletUuid = walletUuid
          ..note = noteText.isEmpty ? null : noteText
          ..date = _selectedDate
          ..createdAt = now
          ..updatedAt = now;
        await ref.read(transactionListProvider.notifier).add(transaction);
      }

      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _defaultWalletUuid(List<WalletModel> wallets) {
    for (final wallet in wallets) {
      if (wallet.isDefault) return wallet.uuid;
    }
    return wallets.isEmpty ? null : wallets.first.uuid;
  }

  /// Daftar dompet yang boleh dipilih: dompet aktif + dompet arsip milik
  /// transaksi yang sedang diedit (agar pemilik lama tetap terlihat).
  List<WalletModel> _selectableWallets(List<WalletModel> all) {
    return all
        .where((w) => !w.isArchived || w.uuid == _walletUuid)
        .toList(growable: false);
  }

  Widget _buildWalletSection(ThemeData theme) {
    final walletsAsync = ref.watch(walletListProvider);

    return walletsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (error, _) => Text(
        'Gagal memuat dompet: $error',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
      data: (all) {
        final wallets = _selectableWallets(all);
        if (wallets.isEmpty) {
          // Belum ada dompet sama sekali — wajib buat dulu.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label('Dompet'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Belum ada dompet',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Transaksi butuh dompet. Buat dompet dulu '
                      'sebelum menyimpan.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WalletFormPage(),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Buat dompet'),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        // Pastikan pilihan valid (default bila belum dipilih / tak ada lagi).
        final selectedUuid =
            (_walletUuid != null && wallets.any((w) => w.uuid == _walletUuid))
            ? _walletUuid
            : _defaultWalletUuid(wallets);
        _walletUuid = selectedUuid;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Label('Dompet'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: wallets.map((w) {
                final active = w.uuid == selectedUuid;
                return FilterChip(
                  label: Text(w.isArchived ? '${w.name} (arsip)' : w.name),
                  avatar: Icon(
                    walletTypeIcons[w.type] ?? Icons.wallet_outlined,
                    size: 16,
                    color: active
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.primary,
                  ),
                  selected: active,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _walletUuid = w.uuid),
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
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localeReady = ref.watch(localeReadyProvider).valueOrNull ?? false;
    final accent = _isIncome ? Colors.green.shade700 : Colors.red.shade700;

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: CustomScrollView(
        slivers: [
          // Header gradient menyatu dengan tema Dashboard.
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
                          _isEditing ? 'Edit Transaksi' : 'Tambah Transaksi',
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
                    // Kartu nominal — hero form ini.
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
                              color: accent,
                            ),
                            decoration: InputDecoration(
                              prefixText: 'Rp ',
                              prefixStyle: theme.textTheme.headlineSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: accent,
                                  ),
                              hintText: '0',
                              hintStyle: TextStyle(
                                color: theme.colorScheme.outline,
                              ),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            validator: (v) => _parseAmount() == null
                                ? 'Jumlah tidak valid'
                                : null,
                          ),
                          const Divider(height: 24),
                          // Pilihan tipe sebagai dua kartu, bukan segmented kaku.
                          Row(
                            children: [
                              Expanded(
                                child: _TypeCard(
                                  label: 'Pemasukan',
                                  icon: Icons.arrow_downward_rounded,
                                  color: Colors.green.shade700,
                                  selected: _isIncome,
                                  onTap: () =>
                                      _onTypeChanged(TransactionType.income),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _TypeCard(
                                  label: 'Pengeluaran',
                                  icon: Icons.arrow_upward_rounded,
                                  color: Colors.red.shade700,
                                  selected: !_isIncome,
                                  onTap: () =>
                                      _onTypeChanged(TransactionType.expense),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Kartu pemilihan dompet (Multi-Wallet).
                    _Card(child: _buildWalletSection(theme)),
                    const SizedBox(height: 12),
                    // Kartu detail: tanggal + kategori + catatan.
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
                                color: theme.colorScheme.surfaceContainerHighest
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
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const _Label('Kategori'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _availableCategories.map((c) {
                              final active = _category == c;
                              return FilterChip(
                                label: Text(c),
                                avatar: Icon(
                                  _iconFor(c),
                                  size: 16,
                                  color: active
                                      ? theme.colorScheme.onPrimary
                                      : theme.colorScheme.primary,
                                ),
                                selected: active,
                                showCheckmark: false,
                                onSelected: (_) => setState(
                                  () => _category = active ? null : c,
                                ),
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
                          if (_category == null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Pilih salah satu kategori',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          if (_isCustomCategory) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _customCategoryController,
                              decoration: InputDecoration(
                                hintText: 'Tulis kategori sendiri…',
                                prefixIcon: const Icon(Icons.edit_outlined),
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
                              validator: (v) =>
                                  _isCustomCategory &&
                                      (v == null || v.trim().isEmpty)
                                  ? 'Kategori wajib diisi'
                                  : null,
                            ),
                          ],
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
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _submitting ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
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
                                        : 'Simpan Transaksi',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 4,
                      children: [
                        _QuickAmount(
                          '25rb',
                          25000,
                          accent,
                          onPick: (v) {
                            setState(() {
                              _amountController.text = _currencyFormat.format(
                                v,
                              );
                            });
                          },
                        ),
                        _QuickAmount(
                          '50rb',
                          50000,
                          accent,
                          onPick: (v) {
                            setState(() {
                              _amountController.text = _currencyFormat.format(
                                v,
                              );
                            });
                          },
                        ),
                        _QuickAmount(
                          '100rb',
                          100000,
                          accent,
                          onPick: (v) {
                            setState(() {
                              _amountController.text = _currencyFormat.format(
                                v,
                              );
                            });
                          },
                        ),
                        _QuickAmount(
                          '500rb',
                          500000,
                          accent,
                          onPick: (v) {
                            setState(() {
                              _amountController.text = _currencyFormat.format(
                                v,
                              );
                            });
                          },
                        ),
                      ],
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

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: selected ? color : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAmount extends StatelessWidget {
  const _QuickAmount(
    this.label,
    this.value,
    this.accent, {
    required this.onPick,
  });

  final String label;
  final double value;
  final Color accent;
  final ValueChanged<double> onPick;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text('+ $label'),
      onPressed: () => onPick(value),
      backgroundColor: accent.withValues(alpha: 0.08),
      side: BorderSide(color: accent.withValues(alpha: 0.25)),
      labelStyle: TextStyle(
        color: accent,
        fontWeight: FontWeight.bold,
        fontSize: 12,
      ),
    );
  }
}
