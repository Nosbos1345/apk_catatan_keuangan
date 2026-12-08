import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/recurring.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Layar transaksi berulang: gaji, kos, langganan, cicilan. Setiap
/// jadwal yang jatuh otomatis dibuatkan transaksi saat aplikasi dibuka.
class RecurringScreen extends StatefulWidget {
  const RecurringScreen({super.key});

  @override
  State<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends State<RecurringScreen> {
  final _repo = TransactionRepository();
  Future<_RecurringData>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<_RecurringData> _load() async {
    final results = await Future.wait([
      _repo.listRecurring(),
      _repo.listWallets(),
      _repo.customCategories(TxnType.expense),
      _repo.customCategories(TxnType.income),
    ]);
    return _RecurringData(
      items: results[0] as List<RecurringItem>,
      wallets: (results[1] as List<Wallet>)
          .map((w) => w.name)
          .toList(),
      customExpense: results[2] as List<String>,
      customIncome: results[3] as List<String>,
    );
  }

  Future<void> _add(_RecurringData data) async {
    final result = await _RecurringDialog.show(
      context,
      wallets: data.wallets,
      customExpense: data.customExpense,
      customIncome: data.customIncome,
    );
    if (result == null) return;
    await _repo.insertRecurring(result);
    final created = await _repo.runDueRecurring();
    _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(created > 0
            ? 'Jadwal disimpan, $created transaksi langsung dibuat'
            : 'Jadwal berulang disimpan'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _edit(_RecurringData data, RecurringItem item) async {
    final result = await _RecurringDialog.show(
      context,
      initial: item,
      wallets: data.wallets,
      customExpense: data.customExpense,
      customIncome: data.customIncome,
    );
    if (result == null) return;
    await _repo.updateRecurring(result);
    await _repo.runDueRecurring();
    _reload();
  }

  Future<void> _toggle(RecurringItem item, bool active) async {
    await _repo.updateRecurring(item.copyWith(active: active));
    if (active) await _repo.runDueRecurring();
    _reload();
  }

  Future<void> _delete(RecurringItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus "${item.label}"?'),
        content: const Text(
            'Jadwal berhenti dibuat. Transaksi yang sudah tercatat '
            'tidak ikut terhapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true || item.id == null) return;
    await _repo.deleteRecurring(item.id!);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Transaksi berulang',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Gaji, kos, langganan, cicilan',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
      body: FutureBuilder<_RecurringData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Gagal memuat jadwal.'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _reload,
                      child: const Text('Coba lagi')),
                ],
              ),
            );
          }
          final data = snap.data!;
          final items = data.items;
          return Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButton: FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () => _add(data),
              icon: const Icon(Icons.add),
              label: const Text('Jadwal',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            body: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(Icons.repeat,
                                color: AppColors.primary, size: 32),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text('Belum ada transaksi berulang',
                              style: text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(
                            'Contoh: gaji tanggal 25, kos tanggal 1, '
                            'langganan tanggal 10. tercatat otomatis.',
                            textAlign: TextAlign.center,
                            style: text.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4,
                        AppSpacing.md, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      return _RecurringCard(
                        item: item,
                        onTap: () => _edit(data, item),
                        onToggle: (v) => _toggle(item, v),
                        onDelete: () => _delete(item),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}

class _RecurringData {
  const _RecurringData({
    required this.items,
    required this.wallets,
    required this.customExpense,
    required this.customIncome,
  });
  final List<RecurringItem> items;
  final List<String> wallets;
  final List<String> customExpense;
  final List<String> customIncome;
}

class _RecurringCard extends StatelessWidget {
  const _RecurringCard({
    required this.item,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  final RecurringItem item;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = categoryMetaOf(item.type, item.category);
    final next = item.nextDue();
    final nextLabel = next == null
        ? (item.active ? 'Menunggu jadwal' : 'Nonaktif')
        : 'Berikutnya ${formatShortDate(next, withYear: true)}';
    return Opacity(
      opacity: item.active ? 1 : 0.55,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: meta.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child:
                      Icon(meta.icon, color: meta.color, size: 22),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700)),
                      Text(
                        '${item.type == TxnType.income ? 'Masuk' : 'Keluar'} '
                        '· tiap tgl ${item.day} · ${item.wallet}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall
                            ?.copyWith(color: AppColors.muted),
                      ),
                      Text(nextLabel,
                          style: text.bodySmall?.copyWith(
                              color: item.active
                                  ? AppColors.primary
                                  : AppColors.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(formatRp(item.amount),
                        style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800)),
                    Switch(
                      value: item.active,
                      onChanged: onToggle,
                    ),
                  ],
                ),
                PopupMenuButton<String>(
                  tooltip: 'Kelola',
                  onSelected: (v) {
                    if (v == 'edit') {
                      onTap();
                    } else if (v == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Ubah')),
                    PopupMenuItem(value: 'delete', child: Text('Hapus')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecurringDialog extends StatefulWidget {
  const _RecurringDialog({
    this.initial,
    required this.wallets,
    required this.customExpense,
    required this.customIncome,
  });

  final RecurringItem? initial;
  final List<String> wallets;
  final List<String> customExpense;
  final List<String> customIncome;

  static Future<RecurringItem?> show(
    BuildContext context, {
    RecurringItem? initial,
    required List<String> wallets,
    required List<String> customExpense,
    required List<String> customIncome,
  }) {
    return showDialog<RecurringItem>(
      context: context,
      builder: (_) => _RecurringDialog(
        initial: initial,
        wallets: wallets,
        customExpense: customExpense,
        customIncome: customIncome,
      ),
    );
  }

  @override
  State<_RecurringDialog> createState() => _RecurringDialogState();
}

class _RecurringDialogState extends State<_RecurringDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late TxnType _type;
  late String _category;
  late String _wallet;
  late int _day;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _type = init?.type ?? TxnType.expense;
    _category = init?.category ??
        (_type == TxnType.expense ? 'Makan' : 'Gaji');
    _wallet = init?.wallet ??
        (widget.wallets.isEmpty ? 'Tunai' : widget.wallets.first);
    _day = init?.day ?? DateTime.now().day;
    _amountCtrl = TextEditingController(
        text: init == null ? '' : formatThousands('${init.amount}'));
    _noteCtrl = TextEditingController(text: init?.note ?? '');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  List<CategoryMeta> get _categories {
    final builtin =
        _type == TxnType.income ? incomeCategories : expenseCategories;
    final custom = _type == TxnType.income
        ? widget.customIncome
        : widget.customExpense;
    return [
      ...builtin,
      for (final name in custom)
        CategoryMeta(
            name, Icons.category_outlined, const Color(0xFF7C7F7A)),
    ];
  }

  void _switchType(TxnType type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      _category = type == TxnType.income ? 'Gaji' : 'Makan';
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isEdit = widget.initial != null;
    return AlertDialog(
      title: Text(isEdit ? 'Ubah jadwal' : 'Jadwal baru'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<TxnType>(
                segments: const [
                  ButtonSegment(
                      value: TxnType.expense, label: Text('Keluar')),
                  ButtonSegment(
                      value: TxnType.income, label: Text('Masuk')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => _switchType(s.first),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _noteCtrl,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Nama jadwal',
                  hintText: 'Contoh: Kos bulanan',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Nama tidak boleh kosong'
                    : null,
              ),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Nominal (Rp)',
                  hintText: 'Contoh: 800.000',
                ),
                validator: (v) => parseAmount(v ?? '') <= 0
                    ? 'Masukkan nominal lebih dari 0'
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration:
                    const InputDecoration(labelText: 'Kategori'),
                items: [
                  for (final c in _categories)
                    DropdownMenuItem(
                        value: c.name,
                        child: Row(
                          children: [
                            Icon(c.icon, size: 18),
                            const SizedBox(width: 8),
                            Text(c.name),
                          ],
                        )),
                ],
                onChanged: (v) => setState(() => _category = v!),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _wallet,
                decoration: const InputDecoration(labelText: 'Dompet'),
                items: [
                  for (final w in widget.wallets)
                    DropdownMenuItem(value: w, child: Text(w)),
                ],
                onChanged: (v) => setState(() => _wallet = v!),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<int>(
                initialValue: _day,
                decoration: const InputDecoration(
                  labelText: 'Tanggal tiap bulan',
                  helperText:
                      'Tanggal 29–31 otomatis jadi akhir bulan bila pendek',
                ),
                items: [
                  for (var d = 1; d <= 31; d++)
                    DropdownMenuItem(value: d, child: Text('Tanggal $d')),
                ],
                onChanged: (v) => setState(() => _day = v!),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Transaksi akan dibuat otomatis saat aplikasi dibuka '
                'pada/lewat tanggal ini.',
                style: text.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(RecurringItem(
              id: widget.initial?.id,
              type: _type,
              amount: parseAmount(_amountCtrl.text),
              category: _category,
              day: _day,
              startDate: widget.initial?.startDate ?? DateTime.now(),
              note: _noteCtrl.text.trim(),
              wallet: _wallet,
              lastRun: widget.initial?.lastRun,
              active: widget.initial?.active ?? true,
            ));
          },
          child: Text(isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}
