import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../home/home_screen.dart';
import 'wallet_dialog.dart';

/// Layar "Kelola Keuangan": daftar dompet (Tunai, DANA, ShopeePay, ...)
/// beserta saldonya. Ketuk kartu untuk riwayat per dompet.
class WalletsScreen extends StatefulWidget {
  const WalletsScreen({super.key});

  @override
  State<WalletsScreen> createState() => WalletsScreenState();
}

class WalletsScreenState extends State<WalletsScreen> {
  final _repo = TransactionRepository();
  Future<List<WalletBalance>>? _future;

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {    setState(() {
      _future = _repo.balances();
    });
  }

  Future<void> _add() async {    final result = await WalletDialog.show(context);
    if (result == null) return;
    final ok = await _repo.addWallet(result);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Nama dompet sudah dipakai'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    reload();
  }

  /// Buka catatan keuangan khusus dompet ini (tampilan seperti Beranda).
  Future<void> _openLedger(WalletBalance w) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HomeScreen(wallet: w.name)),
    );
    if (mounted) reload();
  }

  Future<void> _edit(WalletBalance w) async {
    final result =
        await WalletDialog.show(context, initial: w);
    if (result == null) return;
    final ok = await _repo.renameWallet(w.name, result);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Nama dompet sudah dipakai'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    reload();
  }

  Future<void> _delete(WalletBalance w) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${w.name}?'),
        content: const Text(
            'Dompet ini dihapus dari daftar. Catatan transaksinya '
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
    if (confirm != true) return;
    await _repo.deleteWallet(w.name);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('${w.name} dihapus'),
          behavior: SnackBarBehavior.floating),
    );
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
            Text('Kelola Keuangan',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Dompet & sumber dana',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tambah dompet',
            onPressed: _add,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<WalletBalance>>(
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
                  const Text('Gagal memuat dompet.'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: reload,
                      child: const Text('Coba lagi')),
                ],
              ),
            );
          }
          final items = snap.data!;
          final total = items.fold<int>(
              0, (prev, w) => prev + w.balance);
          return ListView(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, 4, AppSpacing.md, AppSpacing.md),
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius:
                      BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total semua dompet',
                        style: text.bodyMedium
                            ?.copyWith(color: AppColors.muted)),
                    const SizedBox(height: 6),
                    Text(formatRp(total),
                        style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${items.length} dompet',
                        style: text.bodySmall
                            ?.copyWith(color: AppColors.muted)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final w in items) ...[
                _WalletCard(
                  balance: w,
                  onTap: () => _openLedger(w),
                  onEdit: () => _edit(w),
                  onDelete: () => _delete(w),
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.balance,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final WalletBalance balance;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = walletMetaOf(balance.name);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color:
                          meta.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(meta.icon,
                        color: meta.color, size: 22),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(balance.name,
                            style: text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700)),
                        Text('Ketuk untuk buka catatan',
                            style: text.bodySmall?.copyWith(
                                color: AppColors.muted)),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Kelola',
                    onSelected: (v) {
                      if (v == 'edit') {
                        onEdit();
                      } else {
                        onDelete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'edit',
                          child: Text('Ubah')),
                      PopupMenuItem(
                          value: 'delete',
                          child: Text('Hapus')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(formatRp(balance.balance),
                  style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: balance.balance < 0
                          ? AppColors.expense
                          : AppColors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

