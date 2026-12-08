import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/app_lock.dart';
import '../../../core/notifications.dart';
import '../../../core/refresh_bus.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/db/app_database.dart';
import '../../../data/full_backup.dart';
import '../recurring/recurring_screen.dart';
import '../transfer/transfer_sheet.dart';
import '../widgets/text_prompt_dialog.dart';
import 'categories_screen.dart';

/// Pengaturan aplikasi: backup penuh, restore, kunci aplikasi,
/// kategori, dan info versi.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _version = '0.2.0';

  bool _lockEnabled = AppLock.instance.enabled;
  bool _bioEnabled = AppLock.instance.biometricEnabled;
  bool _bioAvailable = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final available = await AppLock.instance.canUseBiometrics();
    if (!mounted) return;
    setState(() => _bioAvailable = available);
  }

  Future<void> _backup() async {
    setState(() => _busy = true);
    try {
      final db = await AppDatabase.instance.database;
      final text = await buildFullBackup(db);
      final now = DateTime.now();
      final stamp = '${now.year}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/catatan-keuangan-backup-$stamp.json');
      await file.writeAsString(text);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Backup Catatan Keuangan',
          text: 'Backup lengkap catatan keuangan',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Gagal membuat backup'),
            behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked == null) return;
      final text = utf8.decode(await picked.readAsBytes());
      final preview = previewFullBackup(text);
      if (!mounted) return;
      final total = preview.rows['transactions'] ?? 0;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore backup?'),
          content: Text(
            'Backup berisi $total transaksi beserta dompet, tagihan, '
            'rencana, anggaran, dan jadwal berulang.\n\n'
            'SEMUA data yang ada sekarang akan diganti dengan isi backup. '
            'Pastikan sudah backup dulu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      setState(() => _busy = true);
      final db = await AppDatabase.instance.database;
      await restoreFullBackup(db, text);
      refreshBus.ping();
      NotificationService.syncFromDb();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup dipulihkan ($total transaksi)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Gagal restore, data lama tidak diubah'),
            behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPin({String title = 'Masukkan PIN'}) {
    return TextPromptDialog.show(
      context,
      title: title,
      hintText: 'PIN 4–6 digit',
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: 6,
      validator: (v) =>
          v.trim().length < 4 ? 'PIN minimal 4 digit' : null,
    );
  }

  Future<void> _enableLock() async {
    final first = await _askPin(title: 'Buat PIN aplikasi');
    if (first == null || !mounted) return;
    final second = await _askPin(title: 'Ulangi PIN');
    if (second == null) return;
    if (first != second) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('PIN tidak sama, coba lagi'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    await AppLock.instance.setPin(first);
    if (!mounted) return;
    setState(() {
      _lockEnabled = true;
      _bioEnabled = AppLock.instance.biometricEnabled;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Kunci aplikasi aktif'),
          behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _disableLock() async {
    final pin = await _askPin(title: 'PIN saat ini');
    if (pin == null) return;
    final ok = await AppLock.instance.verifyPin(pin);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('PIN salah'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    await AppLock.instance.removePin();
    if (!mounted) return;
    setState(() {
      _lockEnabled = false;
      _bioEnabled = false;
    });
  }

  Future<void> _toggleBiometric(bool value) async {
    if (value) {
      final ok = await AppLock.instance.authenticateBiometricPreview();
      if (!ok) return;
    }
    await AppLock.instance.setBiometricEnabled(value);
    if (!mounted) return;
    setState(() => _bioEnabled = value);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pengaturan',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Data, keamanan, dan aplikasi',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4,
              AppSpacing.md, AppSpacing.md),
          children: [
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(minHeight: 3),
              ),
            _SectionLabel('Data'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.backup_outlined,
                        color: AppColors.primary),
                    title: const Text('Backup lengkap (JSON)'),
                    subtitle: const Text(
                        'Semua data: transaksi, dompet, tagihan, rencana, anggaran'),
                    onTap: _backup,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.restore_outlined,
                        color: AppColors.primary),
                    title: const Text('Restore dari backup'),
                    subtitle:
                        const Text('Ganti seluruh data dengan isi file'),
                    onTap: _restore,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _SectionLabel('Fitur'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.repeat,
                        color: AppColors.primary),
                    title: const Text('Transaksi berulang'),
                    subtitle: const Text(
                        'Gaji, kos, langganan yang tercatat otomatis'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const RecurringScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.category_outlined,
                        color: AppColors.primary),
                    title: const Text('Kategori custom'),
                    subtitle: const Text(
                        'Tambah kategori di luar bawaan aplikasi'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const CategoriesScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.swap_horiz,
                        color: AppColors.primary),
                    title: const Text('Transfer antar dompet'),
                    subtitle:
                        const Text('Pindahkan saldo tanpa dobel catat'),
                    onTap: () async {
                      final ok = await TransferSheet.show(context);
                      if (ok == true) refreshBus.ping();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _SectionLabel('Keamanan'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.lock_outline,
                        color: AppColors.primary),
                    title: const Text('Kunci aplikasi'),
                    subtitle: Text(_lockEnabled
                        ? 'PIN aktif • terkunci setelah 1 menit di latar'
                        : 'Minta PIN saat membuka aplikasi'),
                    value: _lockEnabled,
                    onChanged: (v) =>
                        v ? _enableLock() : _disableLock(),
                  ),
                  if (_lockEnabled && _bioAvailable) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.fingerprint,
                          color: AppColors.primary),
                      title: const Text('Buka dengan sidik jari'),
                      subtitle: const Text(
                          'Selain PIN, bisa pakai biometrik HP'),
                      value: _bioEnabled,
                      onChanged: _toggleBiometric,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _SectionLabel('Tentang'),
            Card(
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.info_outline,
                        color: AppColors.primary),
                    title: Text('Catatan Keuangan'),
                    subtitle: Text(
                        'Versi $_version • data tersimpan offline di HP'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined,
                        color: AppColors.primary),
                    title: const Text('Pengingat tagihan & rencana'),
                    subtitle: const Text(
                        'Notifikasi H-1 dan hari-H pukul 09.00 (bisa diatur di pengaturan Android)'),
                    onTap: () => NotificationService.syncFromDb(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800, color: AppColors.ink)),
    );
  }
}
