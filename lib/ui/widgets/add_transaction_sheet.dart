import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Hasil form transaksi: disimpan biasa, atau minta dipindah jadi tagihan.
sealed class TxnSheetResult {
  const TxnSheetResult(this.item);
  final TransactionItem item;
}

class TxnSavedResult extends TxnSheetResult {
  const TxnSavedResult(super.item);
}

class TxnToBillResult extends TxnSheetResult {
  const TxnToBillResult(super.item);
}

/// Form tambah / ubah transaksi. Dipakai lewat showModalBottomSheet
/// supaya tetap satu file dan gampang dikembangkan (mis. tambah
/// foto struk / dompet nanti tinggal tambah field di sini).
class AddTransactionSheet extends StatefulWidget {
  const AddTransactionSheet({super.key, this.initial, this.wallet});

  final TransactionItem? initial;

  /// Dompet default untuk catatan baru (mis. dibuka dari catatan
  /// dompet tertentu). Diabaikan kalau [initial] sudah punya dompet.
  final String? wallet;

  static Future<TxnSheetResult?> show(
    BuildContext context, {
    TransactionItem? initial,
    String? wallet,
  }) {
    return showModalBottomSheet<TxnSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AddTransactionSheet(initial: initial, wallet: wallet),
    );
  }

  @override
  State<AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends State<AddTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  static const _quickAmounts = <int>[
    10000,
    50000,
    100000,
    250000,
    500000,
  ];

  late TxnType _type;
  late String _category;
  late DateTime _date;

  /// Dompet catatan lama dipertahankan apa adanya (Kelola terpisah).
  late String _wallet;

  List<String> _customExpense = const [];
  List<String> _customIncome = const [];

  bool get isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _type = init?.type ?? TxnType.expense;
    _category = init?.category ?? 'Makan';
    _date = init?.date ?? DateTime.now();
    _wallet = init?.wallet ?? widget.wallet ?? 'Tunai';
    if (init != null) {
      _amountCtrl.text = formatThousands('${init.amount}');
      _noteCtrl.text = init.note;
    }
    _loadCustomCategories();
  }

  Future<void> _loadCustomCategories() async {
    final repo = TransactionRepository();
    final results = await Future.wait([
      repo.customCategories(TxnType.expense),
      repo.customCategories(TxnType.income),
    ]);
    if (!mounted) return;
    setState(() {
      _customExpense = results[0];
      _customIncome = results[1];
    });
  }

  List<CategoryMeta> get _categories {
    final builtin =
        _type == TxnType.income ? incomeCategories : expenseCategories;
    final custom =
        _type == TxnType.income ? _customIncome : _customExpense;
    return [
      ...builtin,
      for (final name in custom)
        CategoryMeta(
            name, Icons.category_outlined, const Color(0xFF7C7F7A)),
    ];
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _switchType(TxnType type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      _category = type == TxnType.income
          ? incomeCategories.first.name
          : expenseCategories.first.name;
    });
  }

  void _setAmount(int value) {
    final text = formatThousands('$value');
    _amountCtrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null) setState(() => _date = picked);
  }

  TransactionItem _buildItem() => TransactionItem(
        id: widget.initial?.id,
        type: _type,
        amount: parseAmount(_amountCtrl.text),
        category: _category,
        date: DateTime(_date.year, _date.month, _date.day,
            DateTime.now().hour, DateTime.now().minute),
        note: _noteCtrl.text.trim(),
        wallet: _wallet,
      );

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(TxnSavedResult(_buildItem()));
  }

  /// Pindahkan transaksi ini jadi tagihan (belum lunas).
  Future<void> _convertToBill() async {
    if (!_formKey.currentState!.validate()) return;
    final item = _buildItem();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Jadikan tagihan?'),
        content: Text(
            'Transaksi ${formatRp(item.amount)} akan dihapus, lalu dibuat '
            'catatan Tagihan (belum lunas) di dompet ${item.wallet} jatuh '
            'tempo ${formatShortDate(item.date, withYear: true)}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Jadikan tagihan'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    Navigator.of(context).pop(TxnToBillResult(item));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final categories = _categories;
    final canConvert = isEdit &&
        _type == TxnType.expense &&
        TransactionRepository.isNextMonthOrLater(_date);

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.md,
        right: AppSpacing.md,
        top: AppSpacing.sm,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'Ubah transaksi' : 'Tambah transaksi',
                      style: text.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(99),
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.close,
                          size: 22, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SegmentedButton<TxnType>(
                segments: const [
                  ButtonSegment(
                    value: TxnType.expense,
                    label: Text('Keluar'),
                    icon: Icon(Icons.arrow_upward, size: 18),
                  ),
                  ButtonSegment(
                    value: TxnType.income,
                    label: Text('Masuk'),
                    icon: Icon(Icons.arrow_downward, size: 18),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => _switchType(s.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: AppColors.primary,
                  selectedForegroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Nominal',
                  style:
                      text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorFormatter()],
                decoration: const InputDecoration(
                  prefixText: 'Rp ',
                  hintText: 'Contoh: 50.000',
                ),
                validator: (v) {
                  final amount = parseAmount(v ?? '');
                  if (amount <= 0) return 'Masukkan nominal lebih dari 0';
                  if (amount > 1000000000000) {
                    return 'Nominal terlalu besar';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final quick in _quickAmounts)
                    ActionChip(
                      label: Text(formatRp(quick)),
                      onPressed: () => _setAmount(quick),
                      side: const BorderSide(color: AppColors.line),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('Kategori',
                  style:
                      text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in categories)
                    ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(c.icon, size: 16),
                          const SizedBox(width: 6),
                          Text(c.name),
                        ],
                      ),
                      selected: _category == c.name,
                      onSelected: (_) =>
                          setState(() => _category = c.name),
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        color: _category == c.name
                            ? Colors.white
                            : AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      side: const BorderSide(color: AppColors.line),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('Tanggal',
                  style:
                      text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppColors.line),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 18, color: AppColors.muted),
                      const SizedBox(width: 10),
                      Text(formatShortDate(_date, withYear: true),
                          style: text.bodyMedium),
                      const Spacer(),
                      const Text('Ubah',
                          style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('Catatan (opsional)',
                  style:
                      text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _noteCtrl,
                maxLength: 100,
                decoration: const InputDecoration(
                  hintText: 'Contoh: makan siang di warteg',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              FilledButton(
                onPressed: _submit,
                child: Text(isEdit ? 'Simpan perubahan' : 'Simpan'),
              ),
              if (canConvert) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _convertToBill,
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Jadikan tagihan'),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Hapus transaksi ini & catat sebagai tagihan belum lunas.',
                  textAlign: TextAlign.center,
                  style: text.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
