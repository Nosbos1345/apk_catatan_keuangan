import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../settings/settings_screen.dart';
import '../wallets/wallet_dialog.dart';
import 'home_screen.dart';

/// Tab Beranda: kartu tiap dompet sebagai pintu masuk catatannya,
/// dilengkapi arus bulan berjalan (masuk − keluar) supaya beranda
/// langsung memberi gambaran tanpa menduplikasi total di Kelola.
///
/// Ketuk "Tunai" -> "Catatan Keuangan Tunai", "DANA" -> "Catatan
/// Keuangan DANA", dst.
class HomeWalletListScreen extends StatefulWidget {
  const HomeWalletListScreen({super.key});

  @override
  State<HomeWalletListScreen> createState() => HomeWalletListScreenState();
}

class HomeWalletListScreenState extends State<HomeWalletListScreen> {
  final _repo = TransactionRepository();
  Future<List<WalletMonthStat>>? _future;

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    setState(() {
      _future = _repo.walletMonthStats();
    });
  }

  Future<void> _open(WalletMonthStat w) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HomeScreen(wallet: w.name)),
    );
    if (mounted) reload();
  }

  Future<void> _add() async {
    final name = await WalletDialog.show(context);
    if (name == null) return;
    final ok = await _repo.addWallet(name);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama dompet sudah dipakai'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    reload();
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final month = _capitalize(formatMonthYear(DateTime.now()));
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Catatan Keuangan',
                style:
                    text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            Text('Arus $month',
                style: text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Pengaturan',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const SettingsScreen()),
              );
              if (mounted) reload();
            },
          ),
        ],
      ),
      body: FutureBuilder<List<WalletMonthStat>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _ErrorState(onRetry: reload);
          }
          final items = snap.data!;
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async => reload(),
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  const SizedBox(height: AppSpacing.xl),
                  _EmptyState(onAdd: _add),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.md),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisSpacing: AppSpacing.sm,
                childAspectRatio: 1.22,
              ),
              itemCount: items.length + 1,
              itemBuilder: (context, i) {
                if (i == items.length) {
                  return _AddWalletCard(onTap: _add);
                }
                final w = items[i];
                return _WalletTile(stat: w, onTap: () => _open(w));
              },
            ),
          );
        },
      ),
    );
  }
}

class _WalletTile extends StatelessWidget {
  const _WalletTile({required this.stat, required this.onTap});

  final WalletMonthStat stat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = walletMetaOf(stat.name);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: meta.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(meta.icon, color: meta.color, size: 22),
                  ),
                  const Spacer(),
                  const Icon(Icons.chevron_right,
                      color: AppColors.muted, size: 20),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                stat.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              _FlowLine(stat: stat),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlowLine extends StatelessWidget {
  const _FlowLine({required this.stat});

  final WalletMonthStat stat;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (stat.count == 0) {
      return Text('Belum ada catatan',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: AppColors.muted));
    }
    final positive = stat.net >= 0;
    final color = positive ? AppColors.income : AppColors.expense;
    return Row(
      children: [
        Icon(
          positive ? Icons.trending_up : Icons.trending_down,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '${positive ? '+' : '−'}${formatRp(stat.net.abs())}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

/// Kartu pintasan "+ Tambah dompet" di ujung grid, supaya dompet baru
/// bisa dibuat langsung dari Beranda tanpa pindah ke Kelola.
class _AddWalletCard extends StatelessWidget {
  const _AddWalletCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add,
                    color: AppColors.primary, size: 22),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text('Tambah dompet',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('Sumber dana baru',
                  textAlign: TextAlign.center,
                  style:
                      text.bodySmall?.copyWith(color: AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.account_balance_wallet_outlined,
                  color: AppColors.primary, size: 32),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text('Belum ada dompet',
                style:
                    text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Buat dompet pertamamu (mis. Tunai, DANA) untuk mulai '
              'mencatat pemasukan dan pengeluaran.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Tambah dompet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 48, color: AppColors.expense),
            const SizedBox(height: 12),
            const Text('Gagal memuat dompet.'),
            const SizedBox(height: 12),
            FilledButton(
                onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}
