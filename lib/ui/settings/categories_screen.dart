import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../widgets/text_prompt_dialog.dart';

/// Kelola kategori tambahan buatan user. Kategori bawaan tetap
/// ditampilkan sebagai referensi tapi tidak bisa dihapus.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final _repo = TransactionRepository();
  TxnType _type = TxnType.expense;
  Future<List<String>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = _repo.customCategories(_type);
    });
  }

  void _switchType(TxnType type) {
    if (_type == type) return;
    setState(() => _type = type);
    _reload();
  }

  Future<void> _add() async {
    final name = await TextPromptDialog.show(
      context,
      title: 'Kategori ${_type == TxnType.income ? 'masuk' : 'keluar'} baru',
      labelText: 'Nama kategori',
      hintText: 'Contoh: Donasi',
      maxLength: 20,
      confirmLabel: 'Tambah',
      validator: (v) =>
          v.trim().isEmpty ? 'Nama tidak boleh kosong' : null,
    );
    if (name == null) return;
    final ok = await _repo.addCustomCategory(_type, name);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Kategori kosong, bentrok, atau sudah ada'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    _reload();
  }

  Future<void> _delete(String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus kategori "$name"?'),
        content: const Text(
            'Kategori hilang dari pilihan baru. Transaksi lama yang '
            'memakainya tetap tampil di riwayat.'),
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
    if (confirm != true) return;
    await _repo.deleteCustomCategory(_type, name);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final builtin =
        _type == TxnType.income ? incomeCategories : expenseCategories;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kategori',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Tambahan di luar kategori bawaan',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tambah kategori',
            onPressed: _add,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4,
            AppSpacing.md, AppSpacing.md),
        children: [
          SegmentedButton<TxnType>(
            segments: const [
              ButtonSegment(
                  value: TxnType.expense, label: Text('Pengeluaran')),
              ButtonSegment(
                  value: TxnType.income, label: Text('Pemasukan')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => _switchType(s.first),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Kategori buatanmu',
              style: text.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          FutureBuilder<List<String>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final items = snap.data ?? const <String>[];
              if (items.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      'Belum ada kategori tambahan. Ketuk + untuk membuat.',
                      style: text.bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final name in items) ...[
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.category_outlined,
                            color: AppColors.primary),
                        title: Text(name),
                        trailing: IconButton(
                          tooltip: 'Hapus',
                          icon: const Icon(Icons.delete_outline,
                              color: AppColors.expense),
                          onPressed: () => _delete(name),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Kategori bawaan',
              style: text.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in builtin)
                Chip(
                  avatar: Icon(c.icon, size: 16),
                  label: Text(c.name),
                  side: const BorderSide(color: AppColors.line),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
