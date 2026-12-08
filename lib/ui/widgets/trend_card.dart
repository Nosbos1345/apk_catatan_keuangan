import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/repositories/transaction_repository.dart';

const _monthShort = <int, String>{
  1: 'Jan',
  2: 'Feb',
  3: 'Mar',
  4: 'Apr',
  5: 'Mei',
  6: 'Jun',
  7: 'Jul',
  8: 'Agu',
  9: 'Sep',
  10: 'Okt',
  11: 'Nov',
  12: 'Des',
};

/// Grafik tren 6 bulan: tiap bulan sepasang batang masuk (sage) dan
/// keluar (clay). Ketuk batang untuk loncat ke bulan itu. Bulan yang
/// sedang dilihat ditandai dengan latar sorot.
class TrendCard extends StatelessWidget {
  const TrendCard({
    super.key,
    required this.months,
    required this.onSelect,
    required this.viewedYear,
    required this.viewedMonth,
  });

  final List<MonthTotal> months;
  final void Function(int year, int month) onSelect;

  /// Bulan yang sedang ditampilkan layar (untuk penanda).
  final int viewedYear;
  final int viewedMonth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    var max = 0;
    for (final m in months) {
      if (m.income > max) max = m.income;
      if (m.expense > max) max = m.expense;
    }
    final now = DateTime.now();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tren 6 bulan',
                style: text.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Row(
              children: [
                _Legend(
                    dot: AppColors.income,
                    text:
                        'Masuk ${formatCompact(months.fold<int>(0, (p, e) => p + e.income))}'),
                const SizedBox(width: 12),
                _Legend(
                    dot: AppColors.expense,
                    text:
                        'Keluar ${formatCompact(months.fold<int>(0, (p, e) => p + e.expense))}'),
              ],
            ),
            const SizedBox(height: 4),
            Text('Ketuk batang untuk lihat bulan itu',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 168,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in months)
                    Expanded(
                      child: _MonthColumn(
                        label:
                            '${_monthShort[m.month]}${m.year != now.year ? ' ${m.year % 100}' : ''}',
                        income: m.income,
                        expense: m.expense,
                        max: max,
                        isCurrent: m.year == now.year &&
                            m.month == now.month,
                        isViewed: m.year == viewedYear &&
                            m.month == viewedMonth,
                        onTap: () => onSelect(m.year, m.month),
                      ),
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

class _Legend extends StatelessWidget {
  const _Legend({required this.dot, required this.text});
  final Color dot;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.muted)),
        ),
      ],
    );
  }
}

class _MonthColumn extends StatelessWidget {
  const _MonthColumn({
    required this.label,
    required this.income,
    required this.expense,
    required this.max,
    required this.isCurrent,
    required this.isViewed,
    required this.onTap,
  });

  final String label;
  final int income;
  final int expense;
  final int max;
  final bool isCurrent;
  final bool isViewed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final alpha = isViewed || isCurrent ? 1.0 : 0.55;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: BoxDecoration(
            color: isViewed
                ? AppColors.primarySoft.withValues(alpha: 0.6)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                height: 16,
                child: Text(
                  income == 0 && expense == 0
                      ? ''
                      : (income - expense >= 0 ? '+' : '−') +
                          formatCompact(
                              (income - expense).abs()),
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(
                      color: AppColors.muted, fontSize: 9.5),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: _Bar(
                        fraction:
                            max == 0 ? 0 : income / max,
                        color: AppColors.income.withValues(
                            alpha: alpha),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: _Bar(
                        fraction:
                            max == 0 ? 0 : expense / max,
                        color: AppColors.expense.withValues(
                            alpha: alpha),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(
                    color: isCurrent ? AppColors.ink : AppColors.muted,
                    fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
                  )),
              if (isCurrent)
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: AppColors.muted,
                    shape: BoxShape.circle,
                  ),
                )
              else
                const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: fraction == 0 ? 0.04 : fraction,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: fraction == 0 ? AppColors.line : color,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(4),
            ),
          ),
        ),
      ),
    );
  }
}
