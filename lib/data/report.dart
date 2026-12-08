import 'models/transaction_item.dart';
import 'repositories/transaction_repository.dart';

enum ReportPeriod { weekly, monthly, quarterly, yearly }

/// Rentang laporan mingguan PDF = minggu pertama (1–7) bulan berjalan.
(DateTime, DateTime) weekRange(DateTime now) {
  return monthWeeks(now.year, now.month).first;
}

/// Jendela minggu dalam sebulan: 1–7, 8–14, 15–21, 22–akhir.
/// Mengembalikan daftar (tanggalMulai, tanggalSelesaiEksklusif).
List<(DateTime, DateTime)> monthWeeks(int year, int month) {
  final lastDay = DateTime(year, month + 1, 0).day;
  final windows = <(DateTime, DateTime)>[];
  var startDay = 1;
  while (startDay <= lastDay) {
    var endDay = startDay + 6;
    if (endDay > lastDay) endDay = lastDay;
    windows.add((
      DateTime(year, month, startDay),
      DateTime(year, month, endDay).add(const Duration(days: 1)),
    ));
    startDay = endDay + 1;
  }
  return windows;
}

/// Label ringkas jendela minggu, mis. "1–7".
String weekWindowLabel(DateTime startInclusive, DateTime endExclusive) {
  final endDay = endExclusive.subtract(const Duration(days: 1)).day;
  return '${startInclusive.day}–$endDay';
}

/// Saring daftar harian ke jendela [start] (inklusif) s.d. [end].
List<DayTotal> sliceWeek(
    List<DayTotal> days, DateTime start, DateTime end) {
  return days
      .where((d) =>
          !d.date.isBefore(start) && d.date.isBefore(end))
      .toList();
}

/// Triwulan kalender yang memuat [month]: Q1 Jan–Mar, Q2 Apr–Jun,
/// Q3 Jul–Sep, Q4 Okt–Des.
(DateTime, DateTime) quarterRange(int year, int month) {
  final startMonth = ((month - 1) ~/ 3) * 3 + 1;
  return (
    DateTime(year, startMonth),
    DateTime(year, startMonth + 3),
  );
}

int quarterOf(int month) => ((month - 1) ~/ 3) + 1;

/// Setahun penuh Januari–Desember.
(DateTime, DateTime) yearRange(int year) {
  return (DateTime(year), DateTime(year + 1));
}

const _monthShort = <String>[
  '', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String quarterLabel(int year, int month) {
  final q = quarterOf(month);
  final startMonth = (q - 1) * 3 + 1;
  return 'Triwulan $q · ${_monthShort[startMonth]}–${_monthShort[startMonth + 2]} $year';
}

/// Format rupiah manual (tanpa intl) supaya aman dipakai di PDF:
/// 1500000 -> "Rp 1.500.000"
String formatRpPlain(int value) {
  final neg = value < 0;
  var digits = value.abs().toString();
  final buf = StringBuffer();
  var count = 0;
  for (var i = digits.length - 1; i >= 0; i--) {
    buf.write(digits[i]);
    count++;
    if (count % 3 == 0 && i != 0) buf.write('.');
  }
  digits = buf.toString().split('').reversed.join();
  return '${neg ? '-Rp ' : 'Rp '}$digits';
}

String pdfFileName(ReportPeriod period, DateTime ref) {
  final y = ref.year;
  final m = ref.month.toString().padLeft(2, '0');
  final d = ref.day.toString().padLeft(2, '0');
  switch (period) {
    case ReportPeriod.weekly:
      return 'laporan-mingguan-$y-$m-$d.pdf';
    case ReportPeriod.monthly:
      return 'laporan-bulanan-$y-$m.pdf';
    case ReportPeriod.quarterly:
      return 'laporan-triwulan-$y-Q${quarterOf(ref.month)}.pdf';
    case ReportPeriod.yearly:
      return 'laporan-tahunan-$y.pdf';
  }
}

/// Data siap cetak untuk pembangun PDF.
class ReportData {
  const ReportData({
    required this.title,
    required this.periodLabel,
    required this.summary,
    required this.categories,
    required this.transactions,
    this.dailyExpense = const [],
    this.dailyIncome = const [],
    this.monthLabels = const [],
    this.monthlySummaries = const [],
  });

  final String title;
  final String periodLabel;
  final MonthlySummary summary;
  final List<CategoryTotal> categories;
  final List<TransactionItem> transactions;

  /// Untuk laporan mingguan: rincian per hari.
  final List<DayTotal> dailyExpense;
  final List<DayTotal> dailyIncome;

  /// Untuk laporan triwulan/tahunan: rincian per bulan.
  final List<String> monthLabels;
  final List<MonthlySummary> monthlySummaries;
}
