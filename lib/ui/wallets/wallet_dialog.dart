import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/wallet.dart';

/// Dialog tambah/ubah dompet. Mengembalikan nama dompet yang sudah
/// dirapikan (trim) atau null kalau dibatalkan. Dipakai bersama oleh
/// layar Kelola dan Beranda.
class WalletDialog extends StatefulWidget {
  const WalletDialog({super.key, this.initial});

  final WalletBalance? initial;

  static Future<String?> show(BuildContext context,
      {WalletBalance? initial}) {
    return showDialog<String>(
      context: context,
      builder: (_) => WalletDialog(initial: initial),
    );
  }

  @override
  State<WalletDialog> createState() => _WalletDialogState();
}

class _WalletDialogState extends State<WalletDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial?.name ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    return AlertDialog(
      title: Text(isEdit ? 'Ubah dompet' : 'Tambah dompet'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameCtrl,
              maxLength: 20,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Nama dompet',
                hintText: 'Contoh: Bank BCA',
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Nama tidak boleh kosong'
                  : null,
            ),
            Text(
              'Saldo mengikuti uang sisa dari catatan dompet ini.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.muted),
            ),
          ],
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
            Navigator.of(context).pop(_nameCtrl.text.trim());
          },
          child: Text(isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}
