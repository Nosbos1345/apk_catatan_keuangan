import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Breakdown pengeluaran per kategori tanpa package chart —
/// cukup bar proporsional bawaan Flutter, ringan dan gampang dirawat.
class CategoryBreakdown extends StatelessWidget {
  const CategoryBreakdown({super.key, required this.totals});

  final List<CategoryTotal> totals;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (totals.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pie_chart_outline,
                    color: AppColors.muted),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Belum ada pengeluaran',
                        style: text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      'Catat pengeluaran pertamamu bulan ini.',
                      style: text.bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final max = totals.first.total;
    final shown = totals.take(5).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Keluar per kategori',
                    style: text.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('${totals.length} kategori',
                    style:
                        text.bodySmall?.copyWith(color: AppColors.muted)),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final t in shown) ...[
              _Row(
                category: t.category,
                total: t.total,
                fraction: max == 0 ? 0 : t.total / max,
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.category,
    required this.total,
    required this.fraction,
  });

  final String category;
  final int total;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final meta =
        categoryMetaOf(TxnType.expense, category);
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: meta.color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(meta.icon, size: 18, color: meta.color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(category,
                        style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600)),
                  ),
                  Text(formatRp(total),
                      style: text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: fraction.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: AppColors.surfaceMuted,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(meta.color),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
