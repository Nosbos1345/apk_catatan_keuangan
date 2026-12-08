import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/notifications.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/plan.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Layar "Rencana": target masa depan (mis. liburan + nominal +
/// tanggal). Diingatkan otomatis H-1 lewat notif desain di Beranda.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => PlansScreenState();
}

class PlansScreenState extends State<PlansScreen> {
  final _repo = TransactionRepository();
  Future<List<PlanItem>>? _future;

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    setState(() {
      _future = _repo.listPlans();
    });
  }

  String _countdown(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = target.difference(today).inDays;
    if (diff < 0) return 'Terlewat ${-diff} hari';
    if (diff == 0) return 'Hari ini';
    if (diff == 1) return 'Besok (H-1)';
    return 'H-$diff';
  }

  Future<void> _add() async {
    final result = await _PlanDialog.show(context);
    if (result == null) return;
    await _repo.insertPlan(result);
    await NotificationService.syncFromDb();
    reload();
  }

  Future<void> _edit(PlanItem p) async {
    final result =
        await _PlanDialog.show(context, initial: p);
    if (result == null) return;
    await _repo.updatePlan(result);
    await NotificationService.syncFromDb();
    reload();
  }

  Future<void> _delete(PlanItem p) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus "${p.title}"?'),
        content:
            const Text('Rencana yang dihapus tidak bisa dikembalikan.'),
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
    if (confirm != true || p.id == null) return;
    await _repo.deletePlan(p.id!);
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
            Text('Rencana',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Target masa depan + pengingat H-1',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tambah rencana',
            onPressed: _add,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<PlanItem>>(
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
                  const Text('Gagal memuat rencana.'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: reload,
                      child: const Text('Coba lagi')),
                ],
              ),
            );
          }
          final items = snap.data!;
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding:
                    const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius:
                            BorderRadius.circular(18),
                      ),
                      child: const Icon(
                          Icons.flight_takeoff_outlined,
                          color: AppColors.primary,
                          size: 32),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text('Belum ada rencana',
                        style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      'Contoh: Liburan Rp 2.000.000 tanggal 20 Des. '
                      'H-1 muncul pengingat di Beranda.',
                      textAlign: TextAlign.center,
                      style: text.bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: _add,
                      icon: const Icon(Icons.add),
                      label: const Text('Buat rencana'),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md,
                AppSpacing.sm, AppSpacing.md, AppSpacing.md),
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final p = items[i];
              final now = DateTime.now();
              final urgent = !DateTime(p.date.year, p.date.month,
                      p.date.day)
                  .isAfter(DateTime(
                      now.year, now.month, now.day + 1));
              return Dismissible(
                key: ValueKey(p.id),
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
                  await _delete(p);
                  return false;
                },
                child: Card(
                  child: InkWell(
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    onTap: () => _edit(p),
                    child: Padding(
                      padding:
                          const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: urgent
                                  ? AppColors.amberSoft
                                  : AppColors.primarySoft,
                              borderRadius:
                                  BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.event_outlined,
                              color: urgent
                                  ? AppColors.amber
                                  : AppColors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(p.title,
                                    style: text.bodyMedium?.copyWith(
                                        fontWeight:
                                            FontWeight.w700)),
                                Text(
                                  '${formatShortDate(p.date, withYear: true)}'
                                  '${p.note.isNotEmpty ? ' • ${p.note}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodySmall?.copyWith(
                                      color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.end,
                            children: [
                              Text(formatRp(p.amount),
                                  style: text.bodyMedium?.copyWith(
                                      fontWeight:
                                          FontWeight.w800)),
                              Text(_countdown(p.date),
                                  style: text.bodySmall?.copyWith(
                                      color: urgent
                                          ? AppColors.amber
                                          : AppColors.muted,
                                      fontWeight: urgent
                                          ? FontWeight.w700
                                          : null)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Dialog tambah/ubah rencana.
class _PlanDialog extends StatefulWidget {
  const _PlanDialog({this.initial});

  final PlanItem? initial;

  static Future<PlanItem?> show(BuildContext context,
      {PlanItem? initial}) {
    return showDialog<PlanItem>(
      context: context,
      builder: (_) => _PlanDialog(initial: initial),
    );
  }

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _titleCtrl = TextEditingController(text: init?.title ?? '');
    _amountCtrl = TextEditingController(
        text: formatThousands('${init?.amount ?? 0}'));
    _noteCtrl = TextEditingController(text: init?.note ?? '');
    _date = init?.date ??
        DateTime.now().add(const Duration(days: 7));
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
      firstDate: DateTime.now()
          .subtract(const Duration(days: 1)),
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
      title: Text(isEdit ? 'Ubah rencana' : 'Tambah rencana'),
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
                  labelText: 'Nama rencana',
                  hintText: 'Contoh: Liburan',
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
                  hintText: 'Contoh: 2.000.000',
                ),
                validator: (v) => parseAmount(v ?? '') <= 0
                    ? 'Masukkan nominal lebih dari 0'
                    : null,
              ),
              const SizedBox(height: 12),
              Text('Tanggal target',
                  style: text.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              InkWell(
                onTap: _pickDate,
                borderRadius:
                    BorderRadius.circular(AppRadius.sm),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.line),
                    borderRadius:
                        BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 18, color: AppColors.muted),
                      const SizedBox(width: 10),
                      Text(
                          formatShortDate(_date, withYear: true),
                          style: text.bodyMedium),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteCtrl,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Contoh: ke Bali berdua',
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
            Navigator.of(context).pop(PlanItem(
              id: widget.initial?.id,
              title: _titleCtrl.text.trim(),
              amount: parseAmount(_amountCtrl.text),
              date: _date,
              note: _noteCtrl.text.trim(),
            ));
          },
          child: Text(isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}
