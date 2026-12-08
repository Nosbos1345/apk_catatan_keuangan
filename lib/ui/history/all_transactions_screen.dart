import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/transaction_tile.dart';

/// Layar riwayat tersaring (dibuka dari statistik di beranda atau
/// tombol "Lanjutkan"). Tanpa parameter = seluruh transaksi terbaru-dulu.
class AllTransactionsScreen extends StatefulWidget {
  const AllTransactionsScreen(
      {super.key, this.month, this.type, this.wallet});

  /// Batasi ke bulan tertentu. null = semua bulan.
  final DateTime? month;

  /// Saring jenis transaksi. null = masuk + keluar.
  final TxnType? type;

  /// Batasi ke dompet tertentu. null = semua dompet.
  final String? wallet;

  @override
  State<AllTransactionsScreen> createState() =>
      _AllTransactionsScreenState();
}

class _AllTransactionsScreenState
    extends State<AllTransactionsScreen> {
  final _repo = TransactionRepository();
  final _searchCtrl = TextEditingController();
  Future<List<TransactionItem>>? _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<List<TransactionItem>> _load() async {
    final m = widget.month;
    final list = m == null
        ? await _repo.listAll(wallet: widget.wallet)
        : await _repo.listByMonth(m.year, m.month, wallet: widget.wallet);
    final t = widget.type;
    final filtered =
        t == null ? list : list.where((e) => e.type == t).toList();
    // Terbaru dulu.
    filtered.sort((a, b) {
      final d = b.date.compareTo(a.date);
      return d != 0 ? d : (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return filtered;
  }

  String _title() {
    final m = widget.month;
    String monthLabel = '';
    if (m != null) {
      final raw = formatMonthYear(m);
      monthLabel =
          raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
    }
    final base = switch (widget.type) {
      TxnType.income =>
        monthLabel.isEmpty ? 'Pemasukan' : 'Pemasukan • $monthLabel',
      TxnType.expense =>
        monthLabel.isEmpty ? 'Pengeluaran' : 'Pengeluaran • $monthLabel',
      null => monthLabel.isEmpty ? 'Semua riwayat' : monthLabel,
    };
    return base;
  }

  Future<void> _edit(TransactionItem item) async {
    if (item.groupId != null) {
      final hapus = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Transfer antar dompet'),
          content: const Text(
              'Transaksi ini bagian dari transfer. Untuk menjaga saldo '
              'tetap seimbang, transfer tidak bisa diubah satu sisi. '
              'Hapus transfer lalu buat yang baru?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Hapus transfer'),
            ),
          ],
        ),
      );
      if (hapus == true) await _delete(item);
      return;
    }
    final res =
        await AddTransactionSheet.show(context, initial: item);
    if (res == null) return;
    if (res is TxnToBillResult) {
      await _repo.convertToBill(res.item);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Dipindahkan ke menu Tagihan'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    if (res is! TxnSavedResult) return;
    await _repo.update(res.item);
    _reload();
  }

  Future<void> _delete(TransactionItem item) async {
    if (item.id == null) return;
    await _repo.delete(item.id!);
    _reload();
    if (!mounted) return;
    final isTransfer = item.groupId != null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isTransfer
            ? 'Transfer ${formatRp(item.amount)} dihapus'
            : '${item.category} ${formatRp(item.amount)} dihapus'),
        behavior: SnackBarBehavior.floating,
        action: isTransfer
            ? null
            : SnackBarAction(
                label: 'Urungkan',
                onPressed: () async {
                  await _repo.insert(TransactionItem(
                    type: item.type,
                    amount: item.amount,
                    category: item.category,
                    date: item.date,
                    note: item.note,
                    wallet: item.wallet,
                  ));
                  _reload();
                },
              ),
      ),
    );
  }

  List<TransactionItem> _filtered(List<TransactionItem> items) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return items;
    final amountDigits = q.replaceAll('.', '').replaceAll(' ', '');
    return items.where((t) {
      final hay = '${t.category} ${t.note} ${t.wallet} '
              '${formatRp(t.amount)} ${t.date.year}-${t.date.month}-${t.date.day}'
          .toLowerCase();
      if (hay.contains(q)) return true;
      if (amountDigits.isNotEmpty &&
          '${t.amount}'.contains(amountDigits)) {
        return true;
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_title(),
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: FutureBuilder<List<TransactionItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Gagal memuat riwayat.'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _reload,
                      child: const Text('Coba lagi')),
                ],
              ),
            );
          }
          final items = snap.data!;
          final filtered = _filtered(items);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Cari catatan, kategori, dompet, nominal…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Bersihkan',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(switch (widget.type) {
                        TxnType.income => 'Belum ada pemasukan.',
                        TxnType.expense => 'Belum ada pengeluaran.',
                        null => 'Belum ada transaksi.',
                      }))
                    : filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.all(AppSpacing.lg),
                              child: Text(
                                'Tidak ada hasil untuk "$_query".',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                AppSpacing.sm,
                                AppSpacing.md,
                                AppSpacing.md),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final item = filtered[i];
                              return Dismissible(
                                key: ValueKey(item.id),
                                direction:
                                    DismissDirection.endToStart,
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding:
                                      const EdgeInsets.only(right: 20),
                                  decoration: BoxDecoration(
                                    color: AppColors.expense,
                                    borderRadius: BorderRadius.circular(
                                        AppRadius.md),
                                  ),
                                  child: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.white),
                                ),
                                confirmDismiss: (_) async {
                                  await _delete(item);
                                  return false;
                                },
                                child: TransactionTile(
                                  item: item,
                                  onTap: () => _edit(item),
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
    );
  }
}
