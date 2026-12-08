import 'package:intl/intl.dart';

import 'models/transaction_item.dart';

final _fileDate = DateFormat('yyyy-MM-dd');

/// Ubah daftar transaksi jadi teks CSV (dipakai untuk backup/export).
/// Format kolom: tanggal,tipe,kategori,nominal,catatan,dompet
/// Tanggal ISO (yyyy-MM-dd) supaya gampang dibuka di Excel/Sheets.
String transactionsToCsv(List<TransactionItem> items) {
  final buf =
      StringBuffer('tanggal,tipe,kategori,nominal,catatan,dompet\n');
  for (final t in items) {
    final type = t.type == TxnType.income ? 'masuk' : 'keluar';
    buf.writeln([
      _fileDate.format(t.date),
      type,
      _csvCell(t.category),
      '${t.amount}',
      _csvCell(t.note),
      _csvCell(t.wallet),
    ].join(','));
  }
  return buf.toString();
}

/// Nama file backup, mis. catatan-keuangan-2026-10.csv
/// atau catatan-keuangan-semua.csv
String backupFileName({int? year, int? month}) {
  if (year != null && month != null) {
    final m = month.toString().padLeft(2, '0');
    return 'catatan-keuangan-$year-$m.csv';
  }
  return 'catatan-keuangan-semua.csv';
}

String _csvCell(String value) {
  if (value.contains(RegExp(r'[",\n]'))) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

class CsvImportResult {
  const CsvImportResult({required this.items, required this.invalidRows});
  final List<TransactionItem> items;
  final int invalidRows;
}

/// Baca kembali file hasil export. Baris yang tanggal/tipe/nominalnya
/// tidak valid dihitung sebagai [invalidRows] dan dilewati.
CsvImportResult parseTransactionsCsv(String text) {
  final lines = text.split('\n');
  final header = lines.isEmpty ? '' : lines.first.trim();
  // Terima format lama (5 kolom, tanpa dompet) dan baru (6 kolom).
  final hasWallet =
      header == 'tanggal,tipe,kategori,nominal,catatan,dompet';
  if (!hasWallet &&
      header != 'tanggal,tipe,kategori,nominal,catatan') {
    final nonEmpty =
        lines.where((l) => l.trim().isNotEmpty).length;
    return CsvImportResult(items: const [], invalidRows: nonEmpty);
  }
  final items = <TransactionItem>[];
  var invalid = 0;
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].endsWith('\r')
        ? lines[i].substring(0, lines[i].length - 1)
        : lines[i];
    if (line.trim().isEmpty) continue;
    final cols = _splitCsvLine(line);
    if (cols.length != (hasWallet ? 6 : 5)) {
      invalid++;
      continue;
    }
    final date = _parseDate(cols[0].trim());
    final type = _parseType(cols[1].trim());
    final amount = int.tryParse(cols[3].trim());
    if (date == null || type == null || amount == null || amount <= 0) {
      invalid++;
      continue;
    }
    final category =
        cols[2].trim().isEmpty ? 'Lainnya' : cols[2].trim();
    final wallet = hasWallet && cols[5].trim().isNotEmpty
        ? cols[5].trim()
        : 'Tunai';
    items.add(TransactionItem(
      type: type,
      amount: amount,
      category: category,
      date: date,
      note: cols[4].trim(),
      wallet: wallet,
    ));
  }
  return CsvImportResult(items: items, invalidRows: invalid);
}

DateTime? _parseDate(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return null;
  try {
    final parts = value.split('-').map(int.parse).toList();
    final d = DateTime(parts[0], parts[1], parts[2]);
    // Tolak tanggal mustahil seperti 2026-13-40 (DateTime me-normalisasi).
    if (d.year != parts[0] || d.month != parts[1] || d.day != parts[2]) {
      return null;
    }
    return d;
  } catch (_) {
    return null;
  }
}

TxnType? _parseType(String value) {
  final v = value.toLowerCase();
  if (v == 'masuk' || v == 'income' || v == 'pemasukan') {
    return TxnType.income;
  }
  if (v == 'keluar' || v == 'expense' || v == 'pengeluaran') {
    return TxnType.expense;
  }
  return null;
}

/// Pecah satu baris CSV dengan dukungan field kutip ("...") dan
/// kutip ganda ("") sebagai escape.
List<String> _splitCsvLine(String line) {
  final cols = <String>[];
  final buf = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        buf.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        cols.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
  }
  cols.add(buf.toString());
  return cols;
}
