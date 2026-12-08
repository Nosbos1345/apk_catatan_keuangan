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

/// Diagram selisih harian (masuk − keluar): surplus tumbuh ke atas dari
/// garis nol, defisit tumbuh ke bawah. Tetap digambar manual tanpa
/// package tambahan, mengikuti palet redup app.
class SurplusChart extends StatelessWidget {
  const SurplusChart({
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
    final nets = <({DateTime date, int value})>[];
    var maxAbs = 0;
    var netWeek = 0;
    for (var i = 0; i < daysExpense.length; i++) {
      final income =
          i < daysIncome.length ? daysIncome[i].total : 0;
      final value = income - daysExpense[i].total;
      nets.add((date: daysExpense[i].date, value: value));
      final abs = value.abs();
      if (abs > maxAbs) maxAbs = abs;
      netWeek += value;
    }
    final today = DateTime.now();
    final netColor =
        netWeek < 0 ? AppColors.expense : AppColors.income;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Selisih harian',
                      style: text.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                Text(
                  '${netWeek < 0 ? '−' : '+'}${formatRp(netWeek.abs())}',
                  style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800, color: netColor),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Bersih tanggal $rangeLabel (masuk − keluar)',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, cons) {
                final n = nets.length;
                final sel = selectedDate == null
                    ? -1
                    : nets.indexWhere((e) =>
                        _isSameDay(e.date, selectedDate!));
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
                      height: 190,
                      child: Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.stretch,
                        children: [
                          for (final d in nets)
                            Expanded(
                              child: _DayColumn(
                                day: d.date.day,
                                label: _dayLabels[d.date.weekday] ??
                                    '',
                                value: d.value,
                                maxAbs: maxAbs,
                                isToday: _isSameDay(
                                    d.date, today),
                                selected: selectedDate != null &&
                                    _isSameDay(
                                        d.date, selectedDate!),
                                dimmed: selectedDate != null &&
                                    !_isSameDay(
                                        d.date, selectedDate!),
                                onTap: () =>
                                    onSelect(d.date),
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
                              '${_dayLabels[nets[sel].date.weekday] ?? ''}, ${nets[sel].date.day}',
                          text:
                              'Selisih ${nets[sel].value < 0 ? '−' : '+'}${formatRp(nets[sel].value.abs())}',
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

/// Gelembung rincian yang menempel di atas batang yang disentuh.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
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
                style: textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(text,
                maxLines: 1,
                style: textTheme.labelSmall?.copyWith(
                    color:
                        Colors.white.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.label,
    required this.value,
    required this.maxAbs,
    required this.isToday,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final int day;
  final String label;
  final int value;
  final int maxAbs;
  final bool isToday;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = value < 0
        ? AppColors.expense
        : value > 0
            ? AppColors.income
            : AppColors.muted;
    final sign = value < 0 ? '−' : value > 0 ? '+' : '';
    final fraction = maxAbs == 0 ? 0.0 : value.abs() / maxAbs;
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
            children: [
          SizedBox(
            height: 16,
            child: Text(
              '$sign${formatCompact(value.abs())}',
              maxLines: 1,
              style: text.labelSmall?.copyWith(
                color: color,
                fontSize: 9.5,
                fontWeight:
                    isToday ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Column(
              children: [
                // Paruh atas: surplus (tumbuh ke atas dari garis nol).
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: value > 0 ? fraction : 0.0,
                      child: Container(
                        width: 22,
                        decoration: BoxDecoration(
                          color: value > 0
                              ? AppColors.income.withValues(
                                  alpha: alpha)
                              : Colors.transparent,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Garis nol.
                Container(
                    height: 1.5, color: AppColors.muted),
                // Paruh bawah: defisit (tumbuh ke bawah dari garis nol).
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: FractionallySizedBox(
                      heightFactor: value < 0 ? fraction : 0.0,
                      child: Container(
                        width: 22,
                        decoration: BoxDecoration(
                          color: value < 0
                              ? AppColors.expense.withValues(
                                  alpha: alpha)
                              : Colors.transparent,
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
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
