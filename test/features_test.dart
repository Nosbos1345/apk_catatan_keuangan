import 'package:catatan_keuangan/data/db/app_database.dart';
import 'package:catatan_keuangan/data/full_backup.dart';
import 'package:catatan_keuangan/data/models/recurring.dart';
import 'package:catatan_keuangan/data/models/transaction_item.dart';
import 'package:catatan_keuangan/data/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
      wallet TEXT NOT NULL DEFAULT 'Tunai',
      group_id TEXT
    )
  ''');
  await db.execute(
      'CREATE INDEX idx_transactions_date ON transactions(date)');
  await AppDatabase.createV2Tables(db);
  await AppDatabase.createV3Tables(db);
  await AppDatabase.createV5Tables(db);
  await AppDatabase.createV6Tables(db);
  await AppDatabase.createV8Tables(db);
  await AppDatabase.createV9Tables(db);
  return db;
}

Future<int> _txn(
  Database db,
  String type,
  int amount,
  String wallet,
  int year,
  int month,
  int day, {
  String category = 'Lainnya',
  String note = '',
  String? group,
}) =>
    db.insert('transactions', {
      'type': type,
      'amount': amount,
      'category': category,
      'note': note,
      'date': DateTime(year, month, day).millisecondsSinceEpoch,
      'wallet': wallet,
      'group_id': group,
    });

void main() {
  sqfliteFfiInit();

  test('migrasi v8->v9 menambah group_id dan tabel baru', () async {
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
    await AppDatabase.migrateV8toV9(db);

    final cols = await db.rawQuery('PRAGMA table_info(transactions)');
    expect(cols.map((c) => c['name']).toSet(), contains('group_id'));
    final recurring = await db.rawQuery('PRAGMA table_info(recurring)');
    expect(recurring.isNotEmpty, true);
    final categories =
        await db.rawQuery('PRAGMA table_info(custom_categories)');
    expect(categories.isNotEmpty, true);
    await db.close();
  });

  test('transfer membuat dua sisi bertaut dan tidak mengubah statistik',
      () async {
    final db = await _db();
    final group = await TransactionRepository.transferOf(
      db,
      from: 'Tunai',
      to: 'DANA',
      amount: 50000,
      date: DateTime(2026, 12, 7),
      note: 'tarik tunai',
    );
    final rows = await db.query('transactions');
    expect(rows.length, 2);
    expect(rows.every((r) => r['group_id'] == group), true);
    expect(
      rows.map((r) => r['category']).toSet(),
      {transferCategory},
    );

    final balances = await TransactionRepository.walletBalances(db,
        now: DateTime(2026, 12, 7));
    final byName = {for (final b in balances) b.name: b.balance};
    expect(byName['Tunai'], -50000);
    expect(byName['DANA'], 50000);

    // Transfer bukan pemasukan/pengeluaran.
    final summary = await TransactionRepository.summaryByRangeOf(
        db, DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(summary.income, 0);
    expect(summary.expense, 0);

    final categories =
        await TransactionRepository.expenseByCategoryRangeOf(
            db, DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(categories.any((c) => c.category == transferCategory), false);
    await db.close();
  });

  test('hapus satu sisi transfer ikut menghapus pasangannya', () async {
    final db = await _db();
    await TransactionRepository.transferOf(
      db,
      from: 'Tunai',
      to: 'OVO',
      amount: 20000,
      date: DateTime(2026, 12, 7),
    );
    final rows = await db.query('transactions');
    final id = rows.first['id'] as int;
    final removed = await TransactionRepository.deleteOf(db, id);
    expect(removed, 2);
    expect((await db.query('transactions')).isEmpty, true);
    await db.close();
  });

  test('expense biasa tetap dihitung setelah ada transfer', () async {
    final db = await _db();
    await _txn(db, 'expense', 10000, 'Tunai', 2026, 12, 2,
        category: 'Makan');
    await TransactionRepository.transferOf(
      db,
      from: 'Tunai',
      to: 'DANA',
      amount: 50000,
      date: DateTime(2026, 12, 7),
    );
    final summary = await TransactionRepository.summaryByRangeOf(
        db, DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(summary.expense, 10000);
    final categories =
        await TransactionRepository.expenseByCategoryRangeOf(
            db, DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(categories.length, 1);
    expect(categories.first.category, 'Makan');
    expect(categories.first.total, 10000);
    await db.close();
  });

  test('transaksi berulang dibuat sekali untuk tiap jadwal', () async {
    final db = await _db();
    await db.insert('recurring', {
      'type': 'expense',
      'amount': 800000,
      'category': 'Lainnya',
      'note': 'Kos',
      'wallet': 'Tunai',
      'day': 1,
      'start_date': DateTime(2026, 1, 1).millisecondsSinceEpoch,
      'active': 1,
    });

    final created = await TransactionRepository.runDueRecurringOf(
        db, now: DateTime(2026, 3, 15));
    expect(created, 3); // Jan, Feb, Mar
    final tx = await db.query('transactions', orderBy: 'date ASC');
    expect(tx.length, 3);
    expect(
      DateTime.fromMillisecondsSinceEpoch(tx.first['date'] as int),
      DateTime(2026, 1, 1, 8),
    );

    final again = await TransactionRepository.runDueRecurringOf(
        db, now: DateTime(2026, 3, 15));
    expect(again, 0);
    final recurring = await db.query('recurring');
    expect(
      DateTime.fromMillisecondsSinceEpoch(
          recurring.first['last_run'] as int),
      DateTime(2026, 3, 1),
    );
    await db.close();
  });

  test('tanggal 31 dipotong ke akhir bulan pendek', () async {
    final item = RecurringItem(
      type: TxnType.expense,
      amount: 100000,
      category: 'Lainnya',
      day: 31,
      startDate: DateTime(2026, 1, 1),
    );
    final due = item.dueOccurrences(DateTime(2026, 4, 30));
    expect(due.length, 4);
    expect(due[0].$1, DateTime(2026, 1, 31));
    expect(due[1].$1, DateTime(2026, 2, 28));
    expect(due[2].$1, DateTime(2026, 3, 31));
    expect(due[3].$1, DateTime(2026, 4, 30));
  });

  test('kategori custom menolak duplikat dan nama bawaan', () async {
    final db = await _db();
    expect(
      await TransactionRepository.addCustomCategoryOf(
          db, TxnType.expense, 'Donasi'),
      true,
    );
    expect(
      await TransactionRepository.addCustomCategoryOf(
          db, TxnType.expense, 'donasi'),
      false,
    );
    expect(
      await TransactionRepository.addCustomCategoryOf(
          db, TxnType.expense, 'Makan'),
      false,
    );
    expect(
      await TransactionRepository.addCustomCategoryOf(
          db, TxnType.expense, transferCategory),
      false,
    );
    expect(
      await TransactionRepository.customCategoriesOf(
          db, TxnType.expense),
      ['Donasi'],
    );
    // Nama sama boleh dipakai di tipe lain.
    expect(
      await TransactionRepository.addCustomCategoryOf(
          db, TxnType.income, 'Donasi'),
      true,
    );
    await TransactionRepository.deleteCustomCategoryOf(
        db, TxnType.expense, 'Donasi');
    expect(
      await TransactionRepository.customCategoriesOf(
          db, TxnType.expense),
      isEmpty,
    );
    await db.close();
  });

  test('backup penuh bisa direstore utuh', () async {
    final db = await _db();
    await _txn(db, 'expense', 25000, 'Tunai', 2026, 12, 1,
        category: 'Makan', note: 'warteg');
    await db.insert('plans', {
      'title': 'Liburan',
      'amount': 2000000,
      'date': DateTime(2026, 12, 20).millisecondsSinceEpoch,
      'note': 'Bali',
    });
    await db.insert('bills', {
      'title': 'Listrik',
      'amount': 150000,
      'date': DateTime(2026, 12, 25).millisecondsSinceEpoch,
      'wallet': 'Tunai',
      'note': '',
      'paid': 0,
    });
    await db.insert('recurring', {
      'type': 'income',
      'amount': 3000000,
      'category': 'Gaji',
      'note': 'Gaji',
      'wallet': 'Tunai',
      'day': 25,
      'start_date': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      'active': 1,
    });

    final backup = await buildFullBackup(db, now: DateTime(2026, 12, 7));
    final preview = previewFullBackup(backup);
    expect(preview.rows['transactions'], 1);
    expect(preview.rows['plans'], 1);

    await db.delete('transactions');
    await db.delete('plans');
    await db.delete('bills');
    await db.delete('recurring');

    final result = await restoreFullBackup(db, backup);
    expect(result.rows['transactions'], 1);
    final tx = await db.query('transactions');
    expect(tx.single['note'], 'warteg');
    expect((await db.query('plans')).length, 1);
    expect((await db.query('bills')).length, 1);
    expect((await db.query('recurring')).length, 1);
    await db.close();
  });

  test('restore menolak file yang bukan backup', () async {
    final db = await _db();
    expect(
      () => restoreFullBackup(db, '{"format":"lain"}'),
      throwsFormatException,
    );
    expect(
      () => restoreFullBackup(db, 'bukan json'),
      throwsFormatException,
    );
    await db.close();
  });
}
