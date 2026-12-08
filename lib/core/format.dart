import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final _rp = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _dayMonth = DateFormat('d MMM', 'id_ID');
final _dayMonthYear = DateFormat('d MMM yyyy', 'id_ID');
final _monthYear = DateFormat('MMMM yyyy', 'id_ID');

const _weekdayShort = <int, String>{
  1: 'Sen',
  2: 'Sel',
  3: 'Rab',
  4: 'Kam',
  5: 'Jum',
  6: 'Sab',
  7: 'Min',
};

String formatRp(int value) => _rp.format(value);

String formatShortDate(DateTime date, {bool withYear = false}) {
  final day = _weekdayShort[date.weekday] ?? '';
  final base =
      withYear ? _dayMonthYear.format(date) : _dayMonth.format(date);
  return '$day, $base';
}

String formatMonthYear(DateTime date) => _monthYear.format(date);

/// Format ringkas untuk label diagram, mis. 250000 -> "250rb".
String formatCompact(int value) {
  if (value >= 1000000000) {
    final v = value / 1000000000;
    return '${_trim(v)}M';
  }
  if (value >= 1000000) {
    final v = value / 1000000;
    return '${_trim(v)}jt';
  }
  if (value >= 1000) {
    final v = value / 1000;
    return '${_trim(v)}rb';
  }
  return '$value';
}

String _trim(double v) {
  var s = v.toStringAsFixed(v < 10 ? 1 : 0);
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return s.replaceAll('.', ',');
}

/// Kelompokkan digit per 3 dengan titik: "50000" -> "50.000".
String formatThousands(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (digits.isEmpty) return '';
  final buf = StringBuffer();
  var count = 0;
  for (var i = digits.length - 1; i >= 0; i--) {
    buf.write(digits[i]);
    count++;
    if (count % 3 == 0 && i != 0) buf.write('.');
  }
  return buf.toString().split('').reversed.join();
}

/// Formatter input nominal: titik otomatis tiap 3 digit,
/// kursor selalu di ujung (paling wajar untuk input angka).
class ThousandsSeparatorFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = formatThousands(newValue.text);
    if (formatted.isEmpty) return const TextEditingValue();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Ambil digit saja dari input nominal, mis. "50.000" -> 50000.
int parseAmount(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return 0;
  return int.tryParse(digits) ?? 0;
}
