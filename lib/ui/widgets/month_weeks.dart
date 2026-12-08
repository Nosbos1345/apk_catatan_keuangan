import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/report.dart';
import '../../../data/repositories/transaction_repository.dart';
import 'surplus_chart.dart';
import 'weekly_chart.dart';

/// Bagian chart mingguan yang bisa digeser per minggu (1–7, 8–14,
/// 15–21, 22–akhir) lewat panah atau swipe horizontal. Kedua diagram
/// selalu menampilkan minggu yang sama.
class MonthWeeksSection extends StatefulWidget {
  const MonthWeeksSection({
    super.key,
    required this.year,
    required this.month,
    required this.daysExpense,
    required this.daysIncome,
  });

  final int year;
  final int month;

  /// Rincian harian sebulan penuh (diiris per minggu di sini).
  final List<DayTotal> daysExpense;
  final List<DayTotal> daysIncome;

  @override
  State<MonthWeeksSection> createState() => MonthWeeksSectionState();
}

/// State publik supaya layar utama bisa memanggil [clearSelection]
/// saat pengguna mengetuk area mana pun di luar diagram.
class MonthWeeksSectionState extends State<MonthWeeksSection> {
  int _week = 0;
  DateTime? _selected;
  DateTime? _selectTime;

  @override
  void initState() {
    super.initState();
    _week = _initialWeek();
  }

  /// Minggu yang dibuka pertama kali: minggu berjalan kalau sedang
  /// melihat bulan ini, minggu pertama kalau bulan lain.
  int _initialWeek() {
    final windows = monthWeeks(widget.year, widget.month);
    final now = DateTime.now();
    if (widget.year == now.year && widget.month == now.month) {
      final today = DateTime(now.year, now.month, now.day);
      for (var i = 0; i < windows.length; i++) {
        if (!today.isBefore(windows[i].$1) &&
            today.isBefore(windows[i].$2)) {
          return i;
        }
      }
    }
    return 0;
  }

  @override
  void didUpdateWidget(MonthWeeksSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year ||
        oldWidget.month != widget.month) {
      _week = _initialWeek();
      _selected = null;
    }
  }

  void _go(int delta, int count) {
    setState(() {
      _week = (_week + delta).clamp(0, count - 1);
      _selected = null;
    });
  }

  void _toggleSelect(DateTime? date) {
    if (date == null) return;
    setState(() {
      final cur = _selected;
      _selected = (cur != null &&
              cur.year == date.year &&
              cur.month == date.month &&
              cur.day == date.day)
          ? null
          : date;
      _selectTime = DateTime.now();
    });
  }

  /// Tutup gelembung hari yang dipilih. Dipanggil layar utama untuk
  /// ketukan di mana pun di layar. Dijaga timestamp supaya ketukan
  /// pada batang tidak langsung dibatalkan oleh detector induk.
  void clearSelection() {
    final t = _selectTime;
    if (_selected == null) return;
    if (t != null &&
        DateTime.now().difference(t).inMilliseconds < 350) {
      return;
    }
    setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final windows = monthWeeks(widget.year, widget.month);
    final index = _week.clamp(0, windows.length - 1);
    final (start, end) = windows[index];
    final label = weekWindowLabel(start, end);
    final weekExpense = sliceWeek(widget.daysExpense, start, end);
    final weekIncome = sliceWeek(widget.daysIncome, start, end);

    return Column(
      children: [
        Row(
          children: [
            Text('Minggu ${index + 1}',
                style: text.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const Spacer(),
            IconButton(
              tooltip: 'Minggu sebelumnya',
              visualDensity: VisualDensity.compact,
              onPressed:
                  index > 0 ? () => _go(-1, windows.length) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            SizedBox(
              width: 56,
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            IconButton(
              tooltip: 'Minggu berikutnya',
              visualDensity: VisualDensity.compact,
              onPressed: index < windows.length - 1
                  ? () => _go(1, windows.length)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
          GestureDetector(
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v > 200) {
              _go(-1, windows.length);
            } else if (v < -200) {
              _go(1, windows.length);
            }
          },
          // Gesture vertikal tetap untuk scroll layar.
          child: Column(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: WeeklyChart(
                  key: ValueKey('arus-$index'),
                  daysExpense: weekExpense,
                  daysIncome: weekIncome,
                  rangeLabel: label,
                  selectedDate: _selected,
                  onSelect: _toggleSelect,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: SurplusChart(
                  key: ValueKey('selisih-$index'),
                  daysExpense: weekExpense,
                  daysIncome: weekIncome,
                  rangeLabel: label,
                  selectedDate: _selected,
                  onSelect: _toggleSelect,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
