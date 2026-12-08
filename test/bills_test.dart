import 'package:catatan_keuangan/data/db/app_database.dart';
import 'package:catatan_keuangan/data/models/bill.dart';
import 'package:catatan_keuangan/data/models/transaction_item.dart';
import 'package:catatan_keuangan/data/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Database uji: transactions (dengan dompet) + tabel bills v8.
Future<Database> _db() async {
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE transactions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      amount INTEGER NOT NULL,
      category TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      date INTEGER NOT NULL,
      wallet TEXT NOT NULL DEFAULT 'Tunai'
    )
  ''');
  await AppDatabase.createV8Tables(db);
  return db;
}

Future<int> _bill(Database db, String title, int amount, String wallet,
    int year, int month, int day,
    {bool paid = false}) async {
  return db.insert('bills', {
    'title': title,
    'amount': amount,
    'date': DateTime(year, month, day).millisecondsSinceEpoch,
    'wallet': wallet,
    'note': '',
    'paid': paid ? 1 : 0,
  });
}

Future<void> _txn(Database db, String type, int amount, String wallet,
        int year, int month, int day) =>
    db.insert('transactions', {
      'type': type,
      'amount': amount,
      'category': 'Lainnya',
      'note': '',
      'date': DateTime(year, month, day).millisecondsSinceEpoch,
      'wallet': wallet,
    });

void main() {
  sqfliteFfiInit();

  test('migrasi v7->v8 sediakan tabel tagihan tanpa menghapus rencana',
      () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppDatabase.createV6Tables(db);
    await AppDatabase.migrateV7toV8(db);

    final billCols = await db.rawQuery('PRAGMA table_info(bills)');
    expect(
      billCols.map((c) => c['name']).toSet(),
      {'id', 'title', 'amount', 'date', 'wallet', 'note', 'paid', 'paid_at',
          'txn_id'},
    );
    final planCols = await db.rawQuery('PRAGMA table_info(plans)');
    expect(planCols.isNotEmpty, true);
    await db.close();
  });

  test('tagihan difilter per dompet', () async {
    final db = await _db();
    await _bill(db, 'Listrik', 250000, 'Tunai', 2026, 11, 28);
    await _bill(db, 'Internet', 300000, 'DANA', 2026, 11, 20);

    final all = await db.query('bills');
    expect(all.length, 2);

    final dana =
        await TransactionRepository.unpaidTotalOf(db, wallet: 'DANA');
    expect(dana, 300000);

    final tunai =
        await TransactionRepository.unpaidTotalOf(db, wallet: 'Tunai');
    expect(tunai, 250000);

    expect(await TransactionRepository.unpaidTotalOf(db), 550000);
    await db.close();
  });

  test('unpaidTotalOf hanya menghitung yang belum lunas', () async {
    final db = await _db();
    await _bill(db, 'Listrik', 250000, 'Tunai', 2026, 11, 28);
    await _bill(db, 'Air', 80000, 'Tunai', 2026, 11, 10);
    await _bill(db, 'Sudah', 50000, 'Tunai', 2026, 10, 1, paid: true);

    expect(await TransactionRepository.unpaidTotalOf(db), 330000);
    await db.close();
  });

  test('tandai lunas membuat transaksi Tagihan, batal menghapusnya',
      () async {
    final db = await _db();
    await _bill(db, 'Listrik', 249235, 'Tunai', 2026, 11, 28);
    final bill = Bill.fromMap((await db.query('bills')).first);

    await TransactionRepository.markBillPaidOf(
        db, bill, now: DateTime(2026, 10, 17, 9, 30));

    final txns = await db.query('transactions');
    expect(txns.length, 1);
    final t = txns.first;
    expect(t['type'], 'expense');
    expect(t['amount'], 249235);
    expect(t['category'], 'Tagihan');
    expect(t['wallet'], 'Tunai');
    expect(t['note'], 'Listrik');
    // Bertanggal jatuh tempo (bukan hari pembayaran).
    expect(t['date'], DateTime(2026, 11, 28, 9, 30).millisecondsSinceEpoch);

    final paid = Bill.fromMap((await db.query('bills')).first);
    expect(paid.paid, true);
    expect(paid.txnId, t['id']);
    expect(await TransactionRepository.unpaidTotalOf(db), 0);
    // Saldo dompet ikut turun karena transaksinya sudah masuk.
    expect(await TransactionRepository.walletNetOf(db, 'Tunai'), -249235);

    await TransactionRepository.unmarkBillPaidOf(db, paid);
    expect((await db.query('transactions')).isEmpty, true);
    final reset = Bill.fromMap((await db.query('bills')).first);
    expect(reset.paid, false);
    expect(reset.txnId, null);
    expect(await TransactionRepository.unpaidTotalOf(db), 249235);
    expect(await TransactionRepository.walletNetOf(db, 'Tunai'), 0);
    await db.close();
  });

  test('proyeksi menandai bulan tagihan yang bakal minus', () async {
    final db = await _db();
    // Tunai: Sept +300rb -100rb, Okt -250rb => net sampai akhir Okt -50rb.
    await _txn(db, 'income', 300000, 'Tunai', 2026, 9, 10);
    await _txn(db, 'expense', 100000, 'Tunai', 2026, 9, 20);
    await _txn(db, 'expense', 250000, 'Tunai', 2026, 10, 5);
    // Dompet aman: banyak pemasukan.
    await _txn(db, 'income', 5000000, 'DANA', 2026, 10, 1);

    await _bill(db, 'Listrik', 40000, 'Tunai', 2026, 11, 28);
    await _bill(db, 'Internet', 100000, 'DANA', 2026, 11, 20);

    final projections = await TransactionRepository.billProjections(db);
    final tunai = projections.firstWhere((p) => p.wallet == 'Tunai');
    expect(tunai.month, 11);
    // -50000 (net transaksi) - 40000 (tagihan) = -90000.
    expect(tunai.projected, -90000);
    expect(tunai.deficit, true);

    final dana = projections.firstWhere((p) => p.wallet == 'DANA');
    expect(dana.projected, 5000000 - 100000);
    expect(dana.deficit, false);
    await db.close();
  });

  test('proyeksi kosong kalau tidak ada tagihan belum lunas', () async {
    final db = await _db();
    await _bill(db, 'Lunas', 100000, 'Tunai', 2026, 11, 10, paid: true);
    expect((await TransactionRepository.billProjections(db)).isEmpty, true);
    await db.close();
  });

  test('isNextMonthOrLater: hanya bulan depan ke atas', () {
    final now = DateTime(2026, 10, 17);
    expect(
        TransactionRepository.isNextMonthOrLater(DateTime(2026, 11, 1),
            now: now),
        true);
    expect(
        TransactionRepository.isNextMonthOrLater(DateTime(2026, 11, 28),
            now: now),
        true);
    expect(
        TransactionRepository.isNextMonthOrLater(DateTime(2026, 12, 5),
            now: now),
        true);
    expect(
        TransactionRepository.isNextMonthOrLater(DateTime(2026, 10, 31),
            now: now),
        false);
    expect(
        TransactionRepository.isNextMonthOrLater(DateTime(2026, 10, 17),
            now: now),
        false);
    expect(
        TransactionRepository.isNextMonthOrLater(DateTime(2026, 9, 1),
            now: now),
        false);
  });

  test('konversi transaksi jadi tagihan: pindah lalu hapus asalnya',
      () async {
    final db = await _db();
    await db.insert('transactions', {
      'type': 'expense',
      'amount': 249235,
      'category': 'Tagihan',
      'note': 'shopee pinjam',
      'date': DateTime(2026, 11, 28).millisecondsSinceEpoch,
      'wallet': 'Tunai',
    });
    final item =
        TransactionItem.fromMap((await db.query('transactions')).first);

    final billId =
        await TransactionRepository.convertToBillOf(db, item);
    expect(billId > 0, true);

    // Transaksi asal terhapus (tidak dobel).
    expect((await db.query('transactions')).isEmpty, true);

    final bill = Bill.fromMap((await db.query('bills')).first);
    expect(bill.title, 'shopee pinjam'); // judul dari catatan
    expect(bill.note, 'Tagihan'); // kategori asal disimpan
    expect(bill.amount, 249235);
    expect(bill.wallet, 'Tunai');
    expect(bill.paid, false);
    expect(bill.date, DateTime(2026, 11, 28));
    expect(await TransactionRepository.unpaidTotalOf(db), 249235);
    await db.close();
  });

  test('konversi pakai kategori saat catatan kosong', () async {
    final db = await _db();
    await db.insert('transactions', {
      'type': 'expense',
      'amount': 100000,
      'category': 'Belanja',
      'note': '',
      'date': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      'wallet': 'DANA',
    });
    final item =
        TransactionItem.fromMap((await db.query('transactions')).first);

    await TransactionRepository.convertToBillOf(db, item);
    final bill = Bill.fromMap((await db.query('bills')).first);
    expect(bill.title, 'Belanja');
    expect(bill.wallet, 'DANA');
    await db.close();
  });
}
