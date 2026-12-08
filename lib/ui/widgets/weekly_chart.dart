import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/repositories/transaction_repository.dart';

const _dayLabels = <int, String>{
  1: 'Sen',
  2: 'Sel',
  3: 'Rab',
  4: 'Kam',
  5: 'Jum',
  6: 'Sab',
  7: 'Min',
};

/// Diagram batang ganda tanggal 1–7: tiap hari ada batang keluar
/// (clay) dan batang masuk (sage) berdampingan. Digambar manual dengan
/// widget bawaan (tanpa package chart) supaya ringan.
class WeeklyChart extends StatelessWidget {
  const WeeklyChart({
    super.key,
    required this.daysExpense,
    required this.daysIncome,
    required this.rangeLabel,
    required this.selectedDate,
    required this.onSelect,
  });

  final List<DayTotal> daysExpense;
  final List<DayTotal> daysIncome;
  final String rangeLabel;

  /// Hari yang sedang dipilih (disentuh). null = tidak ada.
  final DateTime? selectedDate;

  /// Dipanggil dengan tanggal hari yang disentuh (atau null untuk batal).
  final ValueChanged<DateTime?> onSelect;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    var max = 0;
    var totalOut = 0;
    var totalIn = 0;
    for (var i = 0; i < daysExpense.length; i++) {
      final out = daysExpense[i].total;
      final income = i < daysIncome.length ? daysIncome[i].total : 0;
      if (out > max) max = out;
      if (income > max) max = income;
      totalOut += out;
      totalIn += income;
    }
    final today = DateTime.now();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Arus tanggal $rangeLabel',
                style: text.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _Legend(
                  dot: AppColors.expense,
                  text: 'Keluar ${formatCompact(totalOut)}',
                ),
                _Legend(
                  dot: AppColors.income,
                  text: 'Masuk ${formatCompact(totalIn)}',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, cons) {
                final n = daysExpense.length;
                final sel = selectedDate == null
                    ? -1
                    : daysExpense.indexWhere((d) =>
                        _isSameDay(d.date, selectedDate!));
                const bubbleW = 148.0;
                final left = sel < 0
                    ? 0.0
                    : (((sel + 0.5) / n) * cons.maxWidth -
                            bubbleW / 2)
                        .clamp(0.0,
                            (cons.maxWidth - bubbleW)
                                .clamp(0.0, double.infinity));
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      height: 182,
                      child: Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.end,
                        children: [
                          for (var i = 0;
                              i < daysExpense.length;
                              i++)
                            Expanded(
                              child: _DayColumn(
                                day: daysExpense[i].date.day,
                        label: _dayLabels[daysExpense[i].date.weekday] ?? '',
                        expense: daysExpense[i].total,
                        income: i < daysIncome.length
                            ? daysIncome[i].total
                            : 0,
                        max: max,
                        isToday: _isSameDay(daysExpense[i].date, today),
                        selected: selectedDate != null &&
                            _isSameDay(
                                daysExpense[i].date, selectedDate!),
                        dimmed: selectedDate != null &&
                            !_isSameDay(
                                daysExpense[i].date, selectedDate!),
                        onTap: () =>
                            onSelect(daysExpense[i].date),
                      ),
                    ),
                ],
              ),
            ),
            if (sel >= 0)
              Positioned(
                top: -6,
                left: left,
                child: _Bubble(
                  title:
                      '${_dayLabels[daysExpense[sel].date.weekday] ?? ''}, ${daysExpense[sel].date.day}',
                  lines: [
                    _BubbleLine(
                        'Masuk ${formatRp(sel < daysIncome.length ? daysIncome[sel].total : 0)}',
                        AppColors.income),
                    _BubbleLine(
                        'Keluar ${formatRp(daysExpense[sel].total)}',
                        AppColors.expense),
                  ],
                ),
              ),
          ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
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
        Text(text,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.muted)),
      ],
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.label,
    required this.expense,
    required this.income,
    required this.max,
    required this.isToday,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final int day;
  final String label;
  final int expense;
  final int income;
  final int max;
  final bool isToday;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final alpha = dimmed ? 0.22 : (isToday || selected ? 1.0 : 0.55);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primarySoft.withValues(alpha: 0.6)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
          SizedBox(
            height: 30,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (expense > 0)
                  Text(formatCompact(expense),
                      maxLines: 1,
                      style: text.labelSmall?.copyWith(
                          color: AppColors.expense, fontSize: 9.5))
                else
                  const SizedBox(height: 13),
                if (income > 0)
                  Text(formatCompact(income),
                      maxLines: 1,
                      style: text.labelSmall?.copyWith(
                          color: AppColors.income, fontSize: 9.5))
                else
                  const SizedBox(height: 13),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _SingleBar(
                    fraction: max == 0 ? 0 : expense / max,
                    color: AppColors.expense
                        .withValues(alpha: alpha),
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: _SingleBar(
                    fraction: max == 0 ? 0 : income / max,
                    color: AppColors.income
                        .withValues(alpha: alpha),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$day',
            style: text.labelSmall?.copyWith(
              color: isToday ? AppColors.ink : AppColors.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: text.labelSmall?.copyWith(
              color: AppColors.muted,
              fontSize: 9.5,
            ),
          ),
          if (isToday)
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

class _BubbleLine {
  const _BubbleLine(this.text, this.color);
  final String text;
  final Color color;
}

/// Gelembung rincian yang menempel di atas batang yang disentuh.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.title, required this.lines});

  final String title;
  final List<_BubbleLine> lines;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(10),
      color: AppColors.ink,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: 10, vertical: 7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: text.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            for (final l in lines)
              Text(l.text,
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _SingleBar extends StatelessWidget {
  const _SingleBar({required this.fraction, required this.color});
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
