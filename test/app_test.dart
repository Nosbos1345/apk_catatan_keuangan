import 'package:catatan_keuangan/core/format.dart';
import 'package:catatan_keuangan/data/csv_backup.dart';
import 'package:catatan_keuangan/data/models/transaction_item.dart';
import 'package:catatan_keuangan/data/report.dart';
import 'package:catatan_keuangan/data/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('parseAmount hanya ambil digit', () {
    expect(parseAmount('50000'), 50000);
    expect(parseAmount('50.000'), 50000);
    expect(parseAmount('Rp 1.250.000'), 1250000);
    expect(parseAmount(''), 0);
    expect(parseAmount('abc'), 0);
  });

  test('formatCompact meringkas angka besar', () {
    expect(formatCompact(0), '0');
    expect(formatCompact(500), '500');
    expect(formatCompact(2500), '2,5rb');
    expect(formatCompact(50000), '50rb');
    expect(formatCompact(1500000), '1,5jt');
  });
  test('monthRange mencakup tepat satu bulan', () {
    final (start, end) = TransactionRepository.monthRange(2026, 10);
    final s = DateTime.fromMillisecondsSinceEpoch(start);
    final e = DateTime.fromMillisecondsSinceEpoch(end);
    expect(s, DateTime(2026, 10, 1));
    expect(e, DateTime(2026, 11, 1));
  });

  test('transactionsToCsv hasilkan header + baris benar', () {
    final items = [
      TransactionItem(
        type: TxnType.expense,
        amount: 50000,
        category: 'Makan',
        date: DateTime(2026, 10, 5),
        note: 'warteg',
      ),
      TransactionItem(
        type: TxnType.income,
        amount: 100000,
        category: 'Gaji',
        date: DateTime(2026, 10, 6),
        note: 'bonus, "spesial"',
      ),
    ];
    final csv = transactionsToCsv(items);
    expect(csv.startsWith('tanggal,tipe,kategori,nominal,catatan,dompet\n'),
        true);
    expect(csv.contains('2026-10-05,keluar,Makan,50000,warteg,Tunai'),
        true);
    expect(
        csv.contains(
            '2026-10-06,masuk,Gaji,100000,"bonus, ""spesial""",Tunai'),
        true);
  });

  test('backupFileName hasilkan nama konsisten', () {
    expect(backupFileName(year: 2026, month: 3),
        'catatan-keuangan-2026-03.csv');
    expect(backupFileName(), 'catatan-keuangan-semua.csv');
  });

  test('parseTransactionsCsv baca balik hasil export', () {
    const csv = 'tanggal,tipe,kategori,nominal,catatan,dompet\n'
        '2026-10-05,keluar,Makan,50000,warteg,DANA\n'
        '2026-10-06,masuk,Gaji,100000,"bonus, ""spesial""",Tunai\n';
    final result = parseTransactionsCsv(csv);
    expect(result.invalidRows, 0);
    expect(result.items.length, 2);
    expect(result.items[0].category, 'Makan');
    expect(result.items[0].date, DateTime(2026, 10, 5));
    expect(result.items[0].wallet, 'DANA');
    expect(result.items[1].type, TxnType.income);
    expect(result.items[1].note, 'bonus, "spesial"');
    expect(result.items[1].wallet, 'Tunai');
  });

  test('parseTransactionsCsv terima format lama tanpa dompet', () {
    const csv = 'tanggal,tipe,kategori,nominal,catatan\n'
        '2026-10-05,keluar,Makan,50000,warteg\n';
    final result = parseTransactionsCsv(csv);
    expect(result.invalidRows, 0);
    expect(result.items.length, 1);
    expect(result.items[0].wallet, 'Tunai');
  });

  test('parseTransactionsCsv lewati baris rusak', () {
    const csv = 'tanggal,tipe,kategori,nominal,catatan\n'
        '2026-10-05,keluar,Makan,50000,ok\n'
        '2026-13-40,keluar,Makan,10000,tanggal ngaco\n'
        '2026-10-06,keluar,Makan,nol,nominal ngaco\n'
        'baris,pendek\n';
    final result = parseTransactionsCsv(csv);
    expect(result.items.length, 1);
    expect(result.invalidRows, 3);
  });

  test('parseTransactionsCsv tolak header asing', () {
    final result = parseTransactionsCsv('hello\nworld\n');
    expect(result.items.isEmpty, true);
    expect(result.invalidRows, 2);
  });

  test('monthWeeks membagi sebulan jadi jendela mingguan', () {
    final okt = monthWeeks(2026, 10);
    expect(okt.length, 5);
    expect(okt.first.$1, DateTime(2026, 10, 1));
    expect(okt.first.$2, DateTime(2026, 10, 8));
    expect(okt.last.$1, DateTime(2026, 10, 29));
    expect(okt.last.$2, DateTime(2026, 11, 1));
    expect(weekWindowLabel(okt[1].$1, okt[1].$2), '8–14');
    expect(weekWindowLabel(okt.last.$1, okt.last.$2), '29–31');
    // Februari 2024 (kabisat, 29 hari): 1–7, 8–14, 15–21, 22–28, 29.
    final feb = monthWeeks(2024, 2);
    expect(feb.length, 5);
    expect(feb.last.$1, DateTime(2024, 2, 29));
    expect(feb.last.$2, DateTime(2024, 3, 1));
  });

  test('sliceWeek ambil hari dalam jendela saja', () {
    final days = [
      for (var d = 1; d <= 20; d++)
        DayTotal(DateTime(2026, 10, d), d * 1000),
    ];
    final sliced =
        sliceWeek(days, DateTime(2026, 10, 8), DateTime(2026, 10, 15));
    expect(sliced.length, 7);
    expect(sliced.first.date.day, 8);
    expect(sliced.last.date.day, 14);
  });

  test('quarterRange petakan bulan ke triwulan benar', () {
    final (s1, e1) = quarterRange(2026, 10);
    expect(s1, DateTime(2026, 10, 1));
    expect(e1, DateTime(2027, 1, 1));
    final (s2, e2) = quarterRange(2026, 2);
    expect(s2, DateTime(2026, 1, 1));
    expect(e2, DateTime(2026, 4, 1));
    expect(quarterLabel(2026, 10), 'Triwulan 4 · Okt–Des 2026');
    expect(quarterLabel(2026, 2), 'Triwulan 1 · Jan–Mar 2026');
  });

  test('formatShortDate sertakan nama hari', () {
    expect(formatShortDate(DateTime(2026, 10, 16)), 'Jum, 16 Okt');
    expect(formatShortDate(DateTime(2026, 10, 16), withYear: true),
        'Jum, 16 Okt 2026');
    expect(formatShortDate(DateTime(2026, 10, 18)), 'Min, 18 Okt');
  });

  test('formatThousands beri titik tiap 3 digit', () {
    expect(formatThousands(''), '');
    expect(formatThousands('0'), '0');
    expect(formatThousands('500'), '500');
    expect(formatThousands('50000'), '50.000');
    expect(formatThousands('1000000'), '1.000.000');
    expect(formatThousands('100000000'), '100.000.000');
    expect(formatThousands('Rp 50.000'), '50.000');
    expect(formatThousands('007'), '7');
  });

  test('formatRpPlain beri titik ribuan', () {
    expect(formatRpPlain(0), 'Rp 0');
    expect(formatRpPlain(50000), 'Rp 50.000');
    expect(formatRpPlain(1500000), 'Rp 1.500.000');
    expect(formatRpPlain(-20000), '-Rp 20.000');
  });

  test('pdfFileName konsisten per periode', () {
    expect(pdfFileName(ReportPeriod.weekly, DateTime(2026, 10, 16)),
        'laporan-mingguan-2026-10-16.pdf');
    expect(pdfFileName(ReportPeriod.monthly, DateTime(2026, 10, 16)),
        'laporan-bulanan-2026-10.pdf');
    expect(pdfFileName(ReportPeriod.quarterly, DateTime(2026, 10, 16)),
        'laporan-triwulan-2026-Q4.pdf');
    expect(pdfFileName(ReportPeriod.yearly, DateTime(2026, 10, 16)),
        'laporan-tahunan-2026.pdf');
  });

  test('yearRange mencakup Januari s.d. Desember', () {
    final (start, end) = yearRange(2026);
    expect(start, DateTime(2026));
    expect(end, DateTime(2027));
    expect(end.difference(start).inDays, 365);
  });
}
