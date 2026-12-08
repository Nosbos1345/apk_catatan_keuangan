import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/notifications.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/bill.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Layar "Tagihan": kewajiban bayar per dompet dengan jatuh tempo.
/// Terpisah dari Rencana (target/tujuan). Tagihan tidak mengubah saldo
/// sampai ditandai lunas; saat lunas dibuat transaksi pengeluaran.
class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key});

  @override
  State<BillsScreen> createState() => BillsScreenState();
}

class _BillsData {
  const _BillsData({
    required this.bills,
    required this.wallets,
    required this.unpaidTotal,
    required this.projections,
  });
  final List<Bill> bills;
  final List<Wallet> wallets;
  final int unpaidTotal;
  final List<BillProjection> projections;
}

class BillsScreenState extends State<BillsScreen> {
  final _repo = TransactionRepository();
  Future<_BillsData>? _future;

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<_BillsData> _load() async {
    final bills = await _repo.listBills();
    final wallets = await _repo.listWallets();
    final total = await _repo.unpaidTotal();
    final projections = await _repo.projections();
    return _BillsData(
      bills: bills,
      wallets: wallets,
      unpaidTotal: total,
      projections: projections,
    );
  }

  Future<void> _add(List<String> walletNames) async {
    if (walletNames.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Buat dompet dulu di menu Kelola'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    final result = await _BillDialog.show(context, walletNames: walletNames);
    if (result == null) return;
    await _repo.insertBill(result);
    await NotificationService.syncFromDb();
    reload();
  }

  Future<void> _edit(Bill b, List<String> walletNames) async {
    final result =
        await _BillDialog.show(context, initial: b, walletNames: walletNames);
    if (result == null) return;
    await _repo.updateBill(result);
    await NotificationService.syncFromDb();
    reload();
  }

  Future<void> _markPaid(Bill b) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tandai "${b.title}" lunas?'),
        content: Text(
            'Pengeluaran ${formatRp(b.amount)} akan tercatat di dompet '
            '${b.wallet} tertanggal ${formatShortDate(b.date, withYear: true)}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Tandai lunas'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await _repo.markBillPaid(b);
    await NotificationService.syncFromDb();
    if (!mounted) return;
    reload();
  }

  Future<void> _unmarkPaid(Bill b) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Batalkan lunas "${b.title}"?'),
        content: Text(
            'Transaksi pengeluaran ${formatRp(b.amount)} akan dihapus dan '
            'saldo dompet ${b.wallet} kembali seperti sebelumnya.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await _repo.unmarkBillPaid(b);
    await NotificationService.syncFromDb();
    if (!mounted) return;
    reload();
  }

  Future<void> _delete(Bill b) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus "${b.title}"?'),
        content: Text(b.paid
            ? 'Tagihan lunas dihapus. Transaksi pengeluarannya tetap ada '
                'di catatan dompet.'
            : 'Tagihan yang dihapus tidak bisa dikembalikan.'),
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
    if (confirm != true || b.id == null) return;
    await _repo.deleteBill(b.id!);
    await NotificationService.syncFromDb();
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tagihan',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Kewajiban bayar per dompet',
                style: text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
      body: FutureBuilder<_BillsData>(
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
                  const Text('Gagal memuat tagihan.'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: reload, child: const Text('Coba lagi')),
                ],
              ),
            );
          }
          final data = snap.data!;
          final walletNames = data.wallets.map((w) => w.name).toList();

          if (data.bills.isEmpty) {
            return _EmptyState(
                onAdd: walletNames.isEmpty
                    ? null
                    : () => _add(walletNames));
          }

          final walletOrder = {
            for (var i = 0; i < data.wallets.length; i++)
              data.wallets[i].name: i
          };
          final groups = <String, List<Bill>>{};
          for (final b in data.bills) {
            groups.putIfAbsent(b.wallet, () => []).add(b);
          }
          final names = groups.keys.toList()
            ..sort((a, b) {
              final ia = walletOrder[a] ?? 1 << 20;
              final ib = walletOrder[b] ?? 1 << 20;
              return ia != ib ? ia.compareTo(ib) : a.compareTo(b);
            });

          final deficits =
              data.projections.where((p) => p.deficit).toList();
          final unpaidCount =
              data.bills.where((b) => !b.paid).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, 4, AppSpacing.md, 96),
            children: [
              for (final p in deficits) ...[
                _DeficitBanner(projection: p),
                const SizedBox(height: AppSpacing.sm),
              ],
              _TotalCard(total: data.unpaidTotal, count: unpaidCount),
              const SizedBox(height: AppSpacing.sm),
              for (final name in names) ...[
                _WalletHeader(
                  name: name,
                  unpaidTotal: groups[name]!
                      .where((b) => !b.paid)
                      .fold(0, (prev, b) => prev + b.amount),
                ),
                const SizedBox(height: 8),
                for (final b in groups[name]!) ...[
                  Dismissible(
                    key: ValueKey(b.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      decoration: BoxDecoration(
                        color: AppColors.expense,
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                      ),
                      child: const Icon(Icons.delete_outline,
                          color: Colors.white),
                    ),
                    confirmDismiss: (_) async {
                      await _delete(b);
                      return false;
                    },
                    child: _BillCard(
                      bill: b,
                      onEdit: () => _edit(b, walletNames),
                      onTogglePaid: () =>
                          b.paid ? _unmarkPaid(b) : _markPaid(b),
                      onDelete: () => _delete(b),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: AppSpacing.xs),
              ],
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () async {
          final data = await _future;
          if (data == null) return;
          await _add(data.wallets.map((w) => w.name).toList());
        },
        icon: const Icon(Icons.add),
        label: const Text('Tambah',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

String _countdown(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  final diff = target.difference(today).inDays;
  if (diff < 0) return 'Terlewat ${-diff} hari';
  if (diff == 0) return 'Jatuh tempo hari ini';
  if (diff == 1) return 'Besok';
  return 'H-$diff';
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.total, required this.count});
  final int total;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total tagihan belum lunas',
              style:
                  text.bodyMedium?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 6),
          Text(formatRp(total),
              style: text.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('$count tagihan',
              style:
                  text.bodySmall?.copyWith(color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _DeficitBanner extends StatelessWidget {
  const _DeficitBanner({required this.projection});
  final BillProjection projection;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = formatMonthYear(
        DateTime(projection.year, projection.month));
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.expenseSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.expense.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: AppColors.expense, size: 22),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Perhatian',
                    style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.expense)),
                const SizedBox(height: 2),
                Text(
                  'Proyeksi saldo ${projection.wallet} di $label minus '
                  '${formatRp(-projection.projected)} setelah tagihan dibayar.',
                  style: text.bodySmall?.copyWith(color: AppColors.ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletHeader extends StatelessWidget {
  const _WalletHeader({required this.name, required this.unpaidTotal});
  final String name;
  final int unpaidTotal;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = walletMetaOf(name);
    return Row(
      children: [
        Icon(meta.icon, size: 18, color: meta.color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(name,
              style: text.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
        ),
        if (unpaidTotal > 0)
          Text('Belum lunas ${formatRp(unpaidTotal)}',
              style: text.bodySmall?.copyWith(color: AppColors.muted)),
      ],
    );
  }
}

class _BillCard extends StatelessWidget {
  const _BillCard({
    required this.bill,
    required this.onEdit,
    required this.onTogglePaid,
    required this.onDelete,
  });

  final Bill bill;
  final VoidCallback onEdit;
  final VoidCallback onTogglePaid;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(bill.date.year, bill.date.month, bill.date.day);
    final urgent = !bill.paid &&
        !due.isAfter(today.add(const Duration(days: 1)));

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bill.paid
                      ? AppColors.surfaceMuted
                      : (urgent ? AppColors.amberSoft : AppColors.primarySoft),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  bill.paid
                      ? Icons.check_circle_outline
                      : Icons.receipt_long_outlined,
                  color: bill.paid
                      ? AppColors.muted
                      : (urgent ? AppColors.amber : AppColors.primary),
                  size: 22,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(bill.title,
                        style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: bill.paid
                                ? AppColors.muted
                                : AppColors.ink)),
                    Text(
                      '${formatShortDate(bill.date, withYear: true)}'
                      '${bill.paid ? ' • Lunas' : ' • ${_countdown(bill.date)}'}'
                      '${bill.note.isNotEmpty ? ' • ${bill.note}' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                          color: urgent
                              ? AppColors.amber
                              : AppColors.muted,
                          fontWeight:
                              urgent ? FontWeight.w700 : null),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(formatRp(bill.amount),
                      style: text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: bill.paid
                              ? AppColors.muted
                              : AppColors.ink)),
                  const SizedBox(height: 2),
                  _StatusChip(paid: bill.paid),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'Tagihan',
                onSelected: (v) {
                  if (v == 'paid') {
                    onTogglePaid();
                  } else if (v == 'edit') {
                    onEdit();
                  } else {
                    onDelete();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'paid',
                    child: Text(bill.paid ? 'Batalkan lunas' : 'Tandai lunas'),
                  ),
                  const PopupMenuItem(value: 'edit', child: Text('Ubah')),
                  const PopupMenuItem(value: 'delete', child: Text('Hapus')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.paid});
  final bool paid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: paid ? AppColors.primarySoft : AppColors.amberSoft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        paid ? 'Lunas' : 'Belum',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: paid ? AppColors.primary : AppColors.amber,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.onAdd});
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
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
              child: const Icon(Icons.receipt_long_outlined,
                  color: AppColors.primary, size: 32),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text('Belum ada tagihan',
                style: text.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Contoh: Listrik Rp 250.000 jatuh tempo 28 Nov di dompet Tunai. '
              'Ditandai lunas saat sudah dibayar.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Buat tagihan'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog tambah/ubah tagihan.
class _BillDialog extends StatefulWidget {
  const _BillDialog({this.initial, required this.walletNames});

  final Bill? initial;
  final List<String> walletNames;

  static Future<Bill?> show(
    BuildContext context, {
    Bill? initial,
    required List<String> walletNames,
  }) {
    return showDialog<Bill>(
      context: context,
      builder: (_) =>
          _BillDialog(initial: initial, walletNames: walletNames),
    );
  }

  @override
  State<_BillDialog> createState() => _BillDialogState();
}

class _BillDialogState extends State<_BillDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _date;
  late String _wallet;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _titleCtrl = TextEditingController(text: init?.title ?? '');
    _amountCtrl = TextEditingController(
        text: init == null ? '' : formatThousands('${init.amount}'));
    _noteCtrl = TextEditingController(text: init?.note ?? '');
    _date = init?.date ?? DateTime.now().add(const Duration(days: 7));
    _wallet = init?.wallet ??
        (widget.walletNames.isNotEmpty ? widget.walletNames.first : 'Tunai');
    if (!widget.walletNames.contains(_wallet)) {
      _wallet = widget.walletNames.isNotEmpty ? widget.walletNames.first : _wallet;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 2)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isEdit = widget.initial != null;
    return AlertDialog(
      title: Text(isEdit ? 'Ubah tagihan' : 'Tambah tagihan'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _titleCtrl,
                maxLength: 30,
                decoration: const InputDecoration(
                  labelText: 'Nama tagihan',
                  hintText: 'Contoh: Listrik',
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
                  hintText: 'Contoh: 250.000',
                ),
                validator: (v) => parseAmount(v ?? '') <= 0
                    ? 'Masukkan nominal lebih dari 0'
                    : null,
              ),
              const SizedBox(height: 12),
              Text('Jatuh tempo',
                  style: text.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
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
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _wallet,
                decoration: const InputDecoration(labelText: 'Dompet'),
                items: [
                  for (final name in widget.walletNames)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _wallet = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteCtrl,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Contoh: token listrik',
                ),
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
            final init = widget.initial;
            Navigator.of(context).pop(Bill(
              id: init?.id,
              title: _titleCtrl.text.trim(),
              amount: parseAmount(_amountCtrl.text),
              date: _date,
              wallet: _wallet,
              note: _noteCtrl.text.trim(),
              paid: init?.paid ?? false,
              paidAt: init?.paidAt,
              txnId: init?.txnId,
            ));
          },
          child: Text(isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}
