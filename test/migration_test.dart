import 'package:catatan_keuangan/data/db/app_database.dart';
import 'package:catatan_keuangan/data/models/transaction_item.dart';
import 'package:catatan_keuangan/data/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
/// Database skema v2: transactions TANPA kolom wallet + tabel v2.
Future<Database> _v2Database() async {
  final db =
      await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE transactions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      amount INTEGER NOT NULL,
      category TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      date INTEGER NOT NULL
    )
  ''');
  await AppDatabase.createV2Tables(db);
  return db;
}

Future<Database> _v1Database() async {
  final db =
      await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE transactions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      amount INTEGER NOT NULL,
      category TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      date INTEGER NOT NULL
    )
  ''');
  return db;
}

Future<void> _insert(Database db, String type, int amount,
    int year, int month, int day) async {
  await db.insert('transactions', {
    'type': type,
    'amount': amount,
    'category': 'Lainnya',
    'note': '',
    'date': DateTime(year, month, day).millisecondsSinceEpoch,
  });
}

void main() {
  sqfliteFfiInit();

  test('migrasi seed total dari bulan-bulan lampau', () async {
    final db = await _v1Database();
    // September: masuk 1jt, keluar 600rb -> sisa 400rb
    await _insert(db, 'income', 1000000, 2026, 9, 5);
    await _insert(db, 'expense', 600000, 2026, 9, 10);
    // Oktober (berjalan): masuk 500rb, keluar 100rb
    await _insert(db, 'income', 500000, 2026, 10, 2);
    await _insert(db, 'expense', 100000, 2026, 10, 3);

    await AppDatabase.migrateV1toV2(db, now: DateTime(2026, 10, 16));

    final meta = await db.query('meta');
    expect(meta.length, 1);
    expect(meta.first['value'], 400000);

    final closings = await db.query('closings');
    expect(closings.length, 1);
    expect(closings.first['year'], 2026);
    expect(closings.first['month'], 9);
    expect(closings.first['amount'], 400000);
    await db.close();
  });

  test('migrasi database kosong hasilkan total nol', () async {
    final db = await _v1Database();
    await AppDatabase.migrateV1toV2(db, now: DateTime(2026, 10, 16));
    final meta = await db.query('meta');
    expect(meta.first['value'], 0);
    final closings = await db.query('closings');
    expect(closings.isEmpty, true);
    await db.close();
  });

  test('bulan minus ikut mengurangi total saat tutup otomatis',
      () async {
    final db = await _v1Database();
    await AppDatabase.createV2Tables(db);
    await db.insert('meta', {'key': 'savings_total', 'value': 500000});
    // September: tanpa pemasukan, keluar 200rb -> sisa -200rb
    await _insert(db, 'expense', 200000, 2026, 9, 10);

    final result =
        await TransactionRepository.autoCloseElapsedMonths(
      db,
      now: DateTime(2026, 10, 16),
    );
    expect(result.count, 1);
    expect(result.moved, -200000);
    final meta = await db.query('meta');
    expect(meta.first['value'], 300000);
    await db.close();
  });

  test('tutup otomatis hanya bulan yang sudah lewat', () async {    final db = await _v1Database();
    await AppDatabase.createV2Tables(db);
    await db.insert('meta', {'key': 'savings_total', 'value': 0});
    await _insert(db, 'income', 1000000, 2026, 9, 5);
    await _insert(db, 'expense', 600000, 2026, 9, 10);
    await _insert(db, 'income', 500000, 2026, 10, 2);
    await _insert(db, 'expense', 100000, 2026, 10, 3);

    // Masih Oktober: hanya September yang ditutup.
    final first = await TransactionRepository.autoCloseElapsedMonths(
      db,
      now: DateTime(2026, 10, 16),
    );
    expect(first.count, 1);
    expect(first.moved, 400000);

    // Idempoten: jalan lagi tidak menutup apa-apa.
    final second = await TransactionRepository.autoCloseElapsedMonths(
      db,
      now: DateTime(2026, 10, 20),
    );
    expect(second.count, 0);

    // Sudah November: Oktober ikut ditutup, total 800rb.
    final third = await TransactionRepository.autoCloseElapsedMonths(
      db,
      now: DateTime(2026, 11, 1),
    );
    expect(third.count, 1);
    expect(third.moved, 400000);
    final meta = await db.query('meta');
    expect(meta.first['value'], 800000);
    await db.close();
  });

  test('migrasi v2->v3 seed dompet dan backfill Tunai', () async {
    final db = await _v2Database();
    await db.insert('transactions', {
      'type': 'expense',
      'amount': 50000,
      'category': 'Makan',
      'note': '',
      'date': DateTime(2026, 10, 5).millisecondsSinceEpoch,
    });

    await AppDatabase.migrateV2toV3(db);

    final wallets = await db.query('wallets');
    expect(wallets.length, 5);
    final rows = await db.query('transactions');
    expect(rows.first['wallet'], 'Tunai');
    await db.close();
  });

  test('uang sisa dompet dihitung dari transaksinya', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    await db.insert('wallets',
        {'name': 'Bank', 'balance': 999999, 'created_at': 1});
    await db.insert('transactions', {
      'type': 'income',
      'amount': 500000,
      'category': 'Gaji',
      'note': '',
      'date': DateTime(2026, 10, 4).millisecondsSinceEpoch,
      'wallet': 'Bank',
    });
    await db.insert('transactions', {
      'type': 'expense',
      'amount': 200000,
      'category': 'Makan',
      'note': '',
      'date': DateTime(2026, 10, 5).millisecondsSinceEpoch,
      'wallet': 'Bank',
    });

    final balances = await TransactionRepository.walletBalances(
        db, now: DateTime(2026, 10, 17));
    final bank = balances.firstWhere((b) => b.name == 'Bank');
    // Saldo kolom manual (999999) diabaikan: 500rb - 200rb = 300rb.
    expect(bank.balance, 300000);
    final tunai = balances.firstWhere((b) => b.name == 'Tunai');
    expect(tunai.balance, 0);
    await db.close();
  });

  test('migrasi v4->v5 sediakan tabel anggaran kosong', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    await AppDatabase.migrateV4toV5(db);
    final cols = await db.rawQuery('PRAGMA table_info(budgets)');
    expect(
        cols.map((c) => c['name']).toSet(),
        {'year', 'month', 'category', 'amount'});
    await db.close();
  });

  test('budgetStatus gabungkan target dan realisasi', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    await AppDatabase.migrateV4toV5(db);
    await db.insert('budgets', {
      'year': 2026,
      'month': 10,
      'category': 'Makan',
      'amount': 1000000,
    });
    await db.insert('budgets', {
      'year': 2026,
      'month': 10,
      'category': 'Transport',
      'amount': 500000,
    });
    Future<void> out(int amount, String cat, int day) =>
        db.insert('transactions', {
          'type': 'expense',
          'amount': amount,
          'category': cat,
          'note': '',
          'date': DateTime(2026, 10, day).millisecondsSinceEpoch,
          'wallet': 'Tunai',
        });
    await out(800000, 'Makan', 5);
    await out(600000, 'Transport', 6);
    // Transaksi beda bulan tidak ikut hitungan.
    await db.insert('transactions', {
      'type': 'expense',
      'amount': 999000,
      'category': 'Makan',
      'note': '',
      'date': DateTime(2026, 9, 15).millisecondsSinceEpoch,
      'wallet': 'Tunai',
    });

    final status =
        await TransactionRepository.budgetStatus(db, 2026, 10);
    expect(status.length, 2);
    final makan = status.firstWhere((s) => s.category == 'Makan');
    expect(makan.spent, 800000);
    expect(makan.remaining, 200000);
    final transport =
        status.firstWhere((s) => s.category == 'Transport');
    expect(transport.spent, 600000);
    expect(transport.fraction > 1, true);
    await db.close();
  });

  test('migrasi v3->v4 pertahankan angka tampil sebagai saldo',
      () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    // Simulasi skema v3 lama: kolom initial, transaksi berlabel dompet.
    await db.execute('DROP TABLE wallets');
    await db.execute('''
      CREATE TABLE wallets(
        name TEXT PRIMARY KEY,
        initial INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.insert('wallets',
        {'name': 'DANA', 'initial': 100000, 'created_at': 1});
    await db.insert('transactions', {
      'type': 'income',
      'amount': 50000,
      'category': 'Gaji',
      'note': '',
      'date': DateTime(2026, 10, 5).millisecondsSinceEpoch,
      'wallet': 'DANA',
    });

    await AppDatabase.migrateV3toV4(db);

    // Migrasi tetap mengisi kolom balance = initial + transaksi.
    final rows = await db.query('wallets',
        where: 'name = ?', whereArgs: ['DANA']);
    expect(rows.first['balance'], 150000);
    // Saldo yang ditampilkan kini dihitung dari transaksi (50rb).
    final balances = await TransactionRepository.walletBalances(
        db, now: DateTime(2026, 10, 17));
    final dana = balances.firstWhere((b) => b.name == 'DANA');
    expect(dana.balance, 50000);
    await db.close();
  });

  test('migrasi v5->v6 sediakan tabel rencana kosong', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV5toV6(db);
    final cols = await db.rawQuery('PRAGMA table_info(plans)');
    expect(
        cols.map((c) => c['name']).toSet(),
        {'id', 'title', 'amount', 'date', 'note'});
    await db.close();
  });

  test('monthlyTrend rangkum 6 bulan berurutan', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    Future<void> txn(
        String type, int amount, int y, int m, int d) =>
        db.insert('transactions', {
          'type': type,
          'amount': amount,
          'category': 'Lainnya',
          'note': '',
          'date': DateTime(y, m, d).millisecondsSinceEpoch,
          'wallet': 'Tunai',
        });
    await txn('income', 1000000, 2026, 8, 5);
    await txn('expense', 400000, 2026, 8, 6);
    await txn('expense', 250000, 2026, 10, 3);

    final trend = await TransactionRepository.monthlyTrend(
      db,
      count: 3,
      now: DateTime(2026, 10, 16),
    );
    expect(trend.length, 3);
    expect(trend[0].month, 8);
    expect(trend[0].income, 1000000);
    expect(trend[0].expense, 400000);
    expect(trend[0].net, 600000);
    expect(trend[1].month, 9);
    expect(trend[1].income, 0);
    expect(trend[2].month, 10);
    expect(trend[2].expense, 250000);
    await db.close();
  });
  test('duePlans hanya hari ini dan besok', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV5toV6(db);
    final now = DateTime(2026, 10, 16, 10, 0);
    Future<void> plan(String title, DateTime date) =>
        db.insert('plans', {
          'title': title,
          'amount': 100000,
          'date': date.millisecondsSinceEpoch,
          'note': '',
        });
    await plan('Kemarin', DateTime(2026, 10, 15));
    await plan('Hari ini', DateTime(2026, 10, 16));
    await plan('Besok', DateTime(2026, 10, 17));
    await plan('Lusa', DateTime(2026, 10, 18));

    final due =
        await TransactionRepository.duePlans(db, now: now);
    expect(due.map((p) => p.title).toList(), ['Hari ini', 'Besok']);
    await db.close();
  });

  test('migrasi v6->v7 membuang tabel mutasi dompet lama', () async {
    final db = await _v2Database();
    await db.execute('CREATE TABLE wallet_entries(id INTEGER PRIMARY KEY)');
    await AppDatabase.migrateV6toV7(db);
    final cols = await db.rawQuery('PRAGMA table_info(wallet_entries)');
    expect(cols.isEmpty, true);
    await db.close();
  });

  test('catatan difilter per dompet', () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    Future<void> txn(
            String wall, String type, int amount, int day) =>
        db.insert('transactions', {
          'type': type,
          'amount': amount,
          'category': 'Makan',
          'note': '',
          'date': DateTime(2026, 10, day).millisecondsSinceEpoch,
          'wallet': wall,
        });
    await txn('Tunai', 'expense', 50000, 5);
    await txn('Tunai', 'income', 200000, 6);
    await txn('DANA', 'expense', 80000, 7);

    final dana = await TransactionRepository.walletBalances(
        db, now: DateTime(2026, 10, 17));
    expect(dana.length, 5); // dompet bawaan tetap ada

    final summary = await summaryByWallet(db, 'DANA');
    expect(summary.income, 0);
    expect(summary.expense, 80000);
    expect(summary.count, 1);

    final tunai = await summaryByWallet(db, 'Tunai');
    expect(tunai.income, 200000);
    expect(tunai.expense, 50000);
    expect(tunai.count, 2);

    final all = await summaryByWallet(db, null);
    expect(all.count, 3);

    final danaList = await listByWallet(db, 'DANA');
    expect(danaList.length, 1);
    expect(danaList.first.wallet, 'DANA');
    await db.close();
  });

  test('uang dompet = bulan sebelumnya + bulan ini, bulan depan belum ikut',
      () async {
    final db = await _v2Database();
    await AppDatabase.migrateV2toV3(db);
    Future<void> txn(String type, int amount, DateTime date) =>
        db.insert('transactions', {
          'type': type,
          'amount': amount,
          'category': 'Makan',
          'note': '',
          'date': date.millisecondsSinceEpoch,
          'wallet': 'Tunai',
        });
    // Bulan lalu: masuk 300rb, keluar 100rb => rekapan 200rb.
    await txn('income', 300000, DateTime(2026, 9, 10));
    await txn('expense', 100000, DateTime(2026, 9, 20));
    // Bulan ini: belum ada pemasukan, keluar 250rb => uang terkini minus.
    await txn('expense', 250000, DateTime(2026, 10, 5));
    // Bulan depan: tagihan 40rb => belum dihitung sekarang.
    await txn('expense', 40000, DateTime(2026, 11, 28));

    // Rekapan bulan-bulan sebelum Oktober.
    final rekap = await TransactionRepository.walletNetBeforeOf(
        db, 'Tunai', DateTime(2026, 10));
    expect(rekap, 200000);

    // Uang terkini = hasil bulan ini saja.
    final terkini = await TransactionRepository.summaryByRangeOf(
        db, DateTime(2026, 10), DateTime(2026, 11),
        wallet: 'Tunai');
    expect(terkini.balance, -250000);

    // Uang sisa dompet = rekapan + bulan ini = 200rb - 250rb.
    // Tagihan 28 Nov belum ikut.
    final balances = await TransactionRepository.walletBalances(
        db, now: DateTime(2026, 10, 17));
    final tunai = balances.firstWhere((b) => b.name == 'Tunai');
    expect(tunai.balance, rekap + terkini.balance);
    expect(tunai.balance, -50000);
    await db.close();
  });
}

Future<MonthlySummary> summaryByWallet(Database db, String? wallet) =>
    TransactionRepository.summaryByRangeOf(
      db,
      DateTime(2026, 10),
      DateTime(2026, 11),
      wallet: wallet,
    );

Future<List<TransactionItem>> listByWallet(Database db, String wallet) =>
    TransactionRepository.listByMonthOf(db, 2026, 10, wallet: wallet);
