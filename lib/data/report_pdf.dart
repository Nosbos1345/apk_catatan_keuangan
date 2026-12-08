import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models/transaction_item.dart';
import 'report.dart';

final _fullDate = DateFormat('d MMM yyyy', 'id_ID');

// Palet redup mengikuti aplikasi.
final _sage = PdfColor.fromHex('#5F6F61');
final _clay = PdfColor.fromHex('#9A5F4C');
final _ink = PdfColors.grey800;
final _muted = PdfColors.grey600;
final _line = PdfColors.grey400;
final _zebra = PdfColor.fromHex('#F4F3EE');

/// Susun laporan PDF dari [ReportData]. Mengembalikan bytes siap tulis.
Future<List<int>> buildReportPdf(ReportData data) async {
  final doc = pw.Document();
  final now = DateTime.now();

  pw.Widget sectionTitle(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(text,
            style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: _ink)),
      );

  pw.TableRow headerRow(List<String> cells) {
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      children: [
        for (var i = 0; i < cells.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.all(5),
            child: pw.Text(cells[i],
                textAlign: i == 0
                    ? pw.TextAlign.left
                    : pw.TextAlign.right,
                style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: _ink)),
          ),
      ],
    );
  }

  pw.TableRow dataRow(List<String> cells,
      {int alignRightFrom = 1, bool zebra = false}) {
    return pw.TableRow(
      decoration:
          zebra ? pw.BoxDecoration(color: _zebra) : null,
      children: [
        for (var i = 0; i < cells.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.all(5),
            child: pw.Text(cells[i],
                textAlign: i >= alignRightFrom
                    ? pw.TextAlign.right
                    : pw.TextAlign.left,
                style:
                    pw.TextStyle(fontSize: 10, color: _ink)),
          ),
      ],
    );
  }

  pw.Widget amountTable(
      List<String> header, List<List<String>> rows) {
    return pw.Table(
      border: pw.TableBorder.all(color: _line, width: 0.5),
      children: [
        headerRow(header),
        for (var i = 0; i < rows.length; i++)
          dataRow(rows[i], zebra: i.isOdd),
      ],
    );
  }

  final content = <pw.Widget>[
    pw.Text(data.title,
        style: pw.TextStyle(
            fontSize: 20,
            fontWeight: pw.FontWeight.bold,
            color: _ink)),
    pw.SizedBox(height: 2),
    pw.Text(data.periodLabel,
        style: pw.TextStyle(fontSize: 12, color: _muted)),
    pw.Text('Dibuat ${_fullDate.format(now)} · Catatan Keuangan',
        style: pw.TextStyle(fontSize: 10, color: _muted)),
    pw.SizedBox(height: 8),
    // Ringkasan.
    pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line),
        borderRadius:
            const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          _summaryCell('Pemasukan', formatRpPlain(data.summary.income),
              _sage),
          _summaryCell(
              'Pengeluaran', formatRpPlain(data.summary.expense), _clay),
          _summaryCell(
              'Selisih',
              '${data.summary.balance < 0 ? '-' : '+'}'
              '${formatRpPlain(data.summary.balance.abs())}',
              data.summary.balance < 0 ? _clay : _sage),
        ],
      ),
    ),
  ];

  if (data.dailyExpense.isNotEmpty) {
    final rows = <List<String>>[];
    for (var i = 0; i < data.dailyExpense.length; i++) {
      final income = i < data.dailyIncome.length
          ? data.dailyIncome[i].total
          : 0;
      final out = data.dailyExpense[i].total;
      rows.add([
        _fullDate.format(data.dailyExpense[i].date),
        formatRpPlain(income),
        formatRpPlain(out),
        '${income - out < 0 ? '-' : '+'}'
            '${formatRpPlain((income - out).abs())}',
      ]);
    }
    content.add(sectionTitle('Rincian harian'));
    content.add(amountTable(
        ['Tanggal', 'Masuk', 'Keluar', 'Selisih'], rows));
  }

  if (data.monthlySummaries.isNotEmpty) {
    final rows = <List<String>>[];
    for (var i = 0; i < data.monthlySummaries.length; i++) {
      final s = data.monthlySummaries[i];
      rows.add([
        data.monthLabels[i],
        formatRpPlain(s.income),
        formatRpPlain(s.expense),
        '${s.balance < 0 ? '-' : '+'}'
            '${formatRpPlain(s.balance.abs())}',
      ]);
    }
    content.add(sectionTitle('Rincian bulanan'));
    content.add(amountTable(
        ['Bulan', 'Masuk', 'Keluar', 'Selisih'], rows));
  }

  if (data.categories.isNotEmpty) {
    content.add(sectionTitle('Pengeluaran per kategori'));
    content.add(amountTable(
        ['Kategori', 'Total'],
        data.categories
            .map((c) => [c.category, formatRpPlain(c.total)])
            .toList()));
  }

  content.add(sectionTitle(
      'Transaksi (${data.transactions.length})'));
  if (data.transactions.isEmpty) {
    content.add(pw.Text('Tidak ada transaksi pada periode ini.',
        style: pw.TextStyle(fontSize: 10, color: _muted)));
  } else {
    content.add(amountTable(
        ['Tanggal', 'Tipe', 'Kategori', 'Nominal', 'Catatan'],
        data.transactions.map((t) {
          final note =
              t.note.length > 28 ? '${t.note.substring(0, 28)}…' : t.note;
          return [
            _fullDate.format(t.date),
            t.type == TxnType.income ? 'Masuk' : 'Keluar',
            t.category,
            formatRpPlain(t.amount),
            note,
          ];
        }).toList()));
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
            style: pw.TextStyle(fontSize: 9, color: _muted)),
      ),
      build: (_) => content,
    ),
  );
  return doc.save();
}

pw.Widget _summaryCell(String label, String value, PdfColor color) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(label,
          style: pw.TextStyle(fontSize: 10, color: _muted)),
      pw.SizedBox(height: 2),
      pw.Text(value,
          style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: color)),
    ],
  );
}
