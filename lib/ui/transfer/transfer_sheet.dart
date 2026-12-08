import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Form transfer antar dompet. Membuat dua transaksi bertaut: keluar
/// dari dompet asal dan masuk ke dompet tujuan.
class TransferSheet extends StatefulWidget {
  const TransferSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const TransferSheet(),
    );
  }

  @override
  State<TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<TransferSheet> {
  final _repo = TransactionRepository();
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  List<String> _wallets = const [];
  String? _from;
  String? _to;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadWallets();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWallets() async {
    final wallets = await _repo.listWallets();
    if (!mounted) return;
    setState(() {
      _wallets = wallets.map((w) => w.name).toList();
      if (_wallets.length >= 2) {
        _from = _wallets[0];
        _to = _wallets[1];
      }
    });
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final from = _from;
    final to = _to;
    if (from == null || to == null || from == to) return;
    setState(() => _saving = true);
    try {
      await _repo.transfer(
        from: from,
        to: to,
        amount: parseAmount(_amountCtrl.text),
        date: _date,
        note: _noteCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Gagal menyimpan transfer'),
            behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.md,
        right: AppSpacing.md,
        top: AppSpacing.sm,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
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
              Text('Transfer antar dompet',
                  style: text.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                'Saldo pindah tanpa dihitung sebagai pemasukan/pengeluaran.',
                style: text.bodySmall?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_wallets.length < 2)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      'Butuh minimal dua dompet. Tambahkan dompet dulu di '
                      'menu Kelola.',
                      style: text.bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _from,
                  decoration: const InputDecoration(
                    labelText: 'Dari dompet',
                  ),
                  items: [
                    for (final w in _wallets)
                      DropdownMenuItem(value: w, child: Text(w)),
                  ],
                  onChanged: (v) => setState(() => _from = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _to,
                  decoration: const InputDecoration(
                    labelText: 'Ke dompet',
                  ),
                  items: [
                    for (final w in _wallets)
                      DropdownMenuItem(value: w, child: Text(w)),
                  ],
                  onChanged: (v) => setState(() => _to = v),
                  validator: (v) => v == _from
                      ? 'Pilih dompet tujuan yang berbeda'
                      : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('Nominal',
                    style: text.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorFormatter()],
                  decoration: const InputDecoration(
                    prefixText: 'Rp ',
                    hintText: 'Contoh: 100.000',
                  ),
                  validator: (v) {
                    final amount = parseAmount(v ?? '');
                    if (amount <= 0) {
                      return 'Masukkan nominal lebih dari 0';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('Tanggal',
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
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: _noteCtrl,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                    hintText: 'Contoh: tarik tunai',
                  ),
                ),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child:
                              CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Transfer'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
