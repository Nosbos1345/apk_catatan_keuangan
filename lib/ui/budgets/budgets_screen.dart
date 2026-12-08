import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../widgets/text_prompt_dialog.dart';

/// Layar "Anggaran": target belanja per kategori untuk bulan tertentu.
/// Realisasi diambil dari transaksi pengeluaran bulan itu.
class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});

  @override
  State<BudgetsScreen> createState() => BudgetsScreenState();
}

class _BudgetData {
  const _BudgetData({
    required this.statuses,
    required this.spentByCategory,
    required this.categories,
    required this.summary,
  });

  final List<BudgetStatus> statuses;
  final Map<String, int> spentByCategory;
  final List<CategoryMeta> categories;
  final MonthlySummary summary;

  int get totalBudget =>
      statuses.fold(0, (prev, s) => prev + s.budget);
  int get totalSpent => summary.expense;
  int get remaining => totalBudget - totalSpent;
}

class BudgetsScreenState extends State<BudgetsScreen> {
  final _repo = TransactionRepository();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Future<_BudgetData>? _future;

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

  Future<_BudgetData> _load() async {
    final results = await Future.wait([
      _repo.budgets(_month.year, _month.month),
      _repo.expenseByCategory(_month.year, _month.month),
      _repo.summaryByMonth(_month.year, _month.month),
      _repo.customCategories(TxnType.expense),
    ]);
    final statuses = results[0] as List<BudgetStatus>;
    final totals = results[1] as List<CategoryTotal>;
    final summary = results[2] as MonthlySummary;
    final custom = results[3] as List<String>;
    final spent = <String, int>{
      for (final t in totals) t.category: t.total,
    };
    final categories = <CategoryMeta>[
      ...expenseCategories,
      for (final name in custom)
        CategoryMeta(
          name,
          Icons.category_outlined,
          const Color(0xFF7C7F7A),
        ),
    ];
    return _BudgetData(
      statuses: statuses,
      spentByCategory: spent,
      categories: categories,
      summary: summary,
    );
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
    reload();
  }

  Future<void> _edit(String category, int current) async {
    final raw = await TextPromptDialog.show(
      context,
      title: 'Anggaran $category',
      initialText: current > 0 ? formatThousands('$current') : '',
      prefixText: 'Rp ',
      hintText: 'Contoh: 500.000',
      helperText: 'Kosongkan / 0 untuk menghapus target',
      keyboardType: TextInputType.number,
      inputFormatters: [ThousandsSeparatorFormatter()],
      confirmLabel: 'Simpan',
      validator: (v) => parseAmount(v) > 1000000000000
          ? 'Nominal terlalu besar'
          : null,
    );
    if (raw == null) return;
    final result = parseAmount(raw);
    await _repo.setBudget(
        _month.year, _month.month, category, result);
    reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result <= 0
            ? 'Anggaran $category dihapus'
            : 'Anggaran $category disimpan'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _copyPrevious() async {
    final copied = await _repo.copyBudgetsFromPrevious(
        _month.year, _month.month);
    reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(copied == 0
            ? 'Bulan sebelumnya belum punya anggaran'
            : '$copied anggaran disalin dari bulan sebelumnya'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Anggaran',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text('Target belanja per kategori',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Salin anggaran bulan lalu',
            onPressed: _copyPrevious,
            icon: const Icon(Icons.copy_all_outlined),
          ),
        ],
      ),
      body: FutureBuilder<_BudgetData>(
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
                  const Text('Gagal memuat anggaran.'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: reload,
                      child: const Text('Coba lagi')),
                ],
              ),
            );
          }
          final data = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4,
                AppSpacing.md, AppSpacing.md),
            children: [
              _MonthBar(
                month: _month,
                onPrev: () => _shiftMonth(-1),
                onNext: () => _shiftMonth(1),
              ),
              const SizedBox(height: AppSpacing.sm),
              _TotalCard(data: data),
              if (data.statuses.isEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      children: [
                        const Icon(Icons.pie_chart_outline,
                            size: 36, color: AppColors.primary),
                        const SizedBox(height: 8),
                        Text('Belum ada anggaran',
                            style: text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          'Ketuk kategori di bawah untuk memasang target '
                          'belanja bulan ini.',
                          textAlign: TextAlign.center,
                          style: text.bodySmall
                              ?.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Text('Kategori',
                  style: text.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final c in _sortedCategories(data)) ...[
                _CategoryRow(
                  category: c,
                  spent: data.spentByCategory[c.name] ?? 0,
                  budget: _budgetOf(data, c.name),
                  onTap: () => _edit(c.name, _budgetOf(data, c.name)),
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }

  static int _budgetOf(_BudgetData data, String category) {
    for (final s in data.statuses) {
      if (s.category == category) return s.budget;
    }
    return 0;
  }

  /// Kategori dengan anggaran dulu (paling terpakai di atas), lalu
  /// kategori yang ada belanjanya, sisanya urutan bawaan.
  static List<CategoryMeta> _sortedCategories(_BudgetData data) {
    final list = [...data.categories];
    int weight(CategoryMeta c) {
      final budget = _budgetOf(data, c.name);
      final spent = data.spentByCategory[c.name] ?? 0;
      if (budget > 0) return 0;
      if (spent > 0) return 1;
      return 2;
    }

    list.sort((a, b) {
      final wa = weight(a);
      final wb = weight(b);
      if (wa != wb) return wa.compareTo(wb);
      final sa = data.spentByCategory[a.name] ?? 0;
      final sb = data.spentByCategory[b.name] ?? 0;
      return sb.compareTo(sa);
    });
    return list;
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.month,
    required this.onPrev,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final raw = formatMonthYear(month);
    final label = raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
    return Row(
      children: [
        IconButton(
          tooltip: 'Bulan sebelumnya',
          onPressed: onPrev,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        IconButton(
          tooltip: 'Bulan berikutnya',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.data});

  final _BudgetData data;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasBudget = data.totalBudget > 0;
    final ratio = hasBudget
        ? (data.totalSpent / data.totalBudget).clamp(0.0, 1.5)
        : 0.0;
    final over = hasBudget && data.totalSpent > data.totalBudget;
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
          Text('Terpakai bulan ini',
              style: text.bodyMedium
                  ?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(formatRp(data.totalSpent),
              style: text.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            hasBudget
                ? 'dari anggaran ${formatRp(data.totalBudget)}'
                : 'Belum ada anggaran bulan ini',
            style: text.bodySmall?.copyWith(color: AppColors.muted),
          ),
          if (hasBudget) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: AppColors.surfaceMuted,
                valueColor: AlwaysStoppedAnimation<Color>(
                  over
                      ? AppColors.expense
                      : (ratio > 0.8
                          ? AppColors.amber
                          : AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              over
                  ? 'Lewat ${formatRp(-data.remaining)} dari anggaran'
                  : 'Sisa ${formatRp(data.remaining)}',
              style: text.bodySmall?.copyWith(
                color: over ? AppColors.expense : AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.spent,
    required this.budget,
    required this.onTap,
  });

  final CategoryMeta category;
  final int spent;
  final int budget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasBudget = budget > 0;
    final ratio = hasBudget ? (spent / budget).clamp(0.0, 1.5) : 0.0;
    final over = hasBudget && spent > budget;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: category.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(category.icon,
                        color: category.color, size: 20),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name,
                            style: text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700)),
                        Text(
                          hasBudget
                              ? '${formatRp(spent)} / ${formatRp(budget)}'
                              : (spent > 0
                                  ? 'Terpakai ${formatRp(spent)}'
                                  : 'Belum diatur'),
                          style: text.bodySmall?.copyWith(
                            color: over
                                ? AppColors.expense
                                : AppColors.muted,
                            fontWeight:
                                over ? FontWeight.w700 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right,
                      size: 20, color: AppColors.muted),
                ],
              ),
              if (hasBudget) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: AppColors.surfaceMuted,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      over
                          ? AppColors.expense
                          : (ratio > 0.8
                              ? AppColors.amber
                              : AppColors.primary),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
