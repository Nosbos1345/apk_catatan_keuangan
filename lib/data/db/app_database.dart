import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Database lokal offline (SQLite).
///
/// v6 menambah rencana masa depan (mis. liburan + nominal + tanggal):
/// - tabel [plans]: target yang diingatkan H-1 lewat notif desain.
/// v7 hanya menyimpan nomor versi setelah fitur mutasi dompet dibuang;
/// migrasinya cuma membersihkan tabel lama.
/// v8 menambah tagihan (kewajiban bayar per dompet):
/// - tabel [bills]: judul + nominal + jatuh tempo + dompet + status lunas.
/// v9 menambah transfer antar dompet, transaksi berulang, dan kategori
/// buatan user:
/// - kolom [transactions.group_id] menautkan dua sisi transfer.
/// - tabel [recurring]: jadwal transaksi otomatis bulanan.
/// - tabel [custom_categories]: kategori tambahan di luar bawaan.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _version = 9;
  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    final created = await _open();
    _db = created;
    return created;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'catatan_keuangan.db');
    return openDatabase(
      path,
      version: _version,
      onCreate: (db, version) async {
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
        await db.execute(
          'CREATE INDEX idx_transactions_date ON transactions(date)',
        );
        await createV2Tables(db);
        await createV3Tables(db);
        await createV5Tables(db);
        await createV6Tables(db);
        await createV8Tables(db);
        await createV9Tables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await migrateV1toV2(db, now: DateTime.now());
        }
        if (oldVersion < 3) {
          await migrateV2toV3(db);
        }
        if (oldVersion < 4) {
          await migrateV3toV4(db);
        }
        if (oldVersion < 5) {
          await migrateV4toV5(db);
        }
        if (oldVersion < 6) {
          await migrateV5toV6(db);
        }
        if (oldVersion < 7) {
          await migrateV6toV7(db);
        }
        if (oldVersion < 8) {
          await migrateV7toV8(db);
        }
        if (oldVersion < 9) {
          await migrateV8toV9(db);
        }
      },
    );
  }

  static Future<void> createV2Tables(Database db) async {    await db.execute('''
      CREATE TABLE IF NOT EXISTS closings(
        year INTEGER NOT NULL,
        month INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        closed_at INTEGER NOT NULL,
        PRIMARY KEY (year, month)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS meta(
        key TEXT PRIMARY KEY,
        value INTEGER NOT NULL
      )
    ''');
  }

  /// Migrasi v1 -> v2. Dipisah jadi fungsi static supaya bisa diuji
  /// langsung tanpa butuh path database HP.
  ///
  /// - Total awal = sisa bersih transaksi SEBELUM bulan berjalan.
  /// - Bulan-bulan sebelum bulan berjalan otomatis dianggap sudah
  ///   ditutup (supaya tidak terhitung ganda).
  /// - Bulan berjalan tetap terbuka; user menutupnya sendiri nanti.
  static Future<void> migrateV1toV2(Database db,
      {required DateTime now}) async {
    await createV2Tables(db);
    final firstOfMonth =
        DateTime(now.year, now.month).millisecondsSinceEpoch;

    final seedRows = await db.rawQuery(
      'SELECT SUM(CASE WHEN type = ? THEN amount ELSE -amount END) as net '
      'FROM transactions WHERE date < ?',
      ['income', firstOfMonth],
    );
    final seed = (seedRows.first['net'] as num?)?.toInt() ?? 0;
    await db.insert(
      'meta',
      {'key': 'savings_total', 'value': seed},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final pastMonths = await db.rawQuery(
      "SELECT strftime('%Y', date / 1000, 'unixepoch') as y, "
      "strftime('%m', date / 1000, 'unixepoch') as m, "
      'SUM(CASE WHEN type = ? THEN amount ELSE -amount END) as net '
      'FROM transactions WHERE date < ? GROUP BY y, m',
      ['income', firstOfMonth],
    );
    final batch = db.batch();
    for (final r in pastMonths) {
      batch.insert(
        'closings',
        {
          'year': int.parse(r['y'] as String),
          'month': int.parse(r['m'] as String),
          'amount': (r['net'] as num?)?.toInt() ?? 0,
          'closed_at': now.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Dompet bawaan untuk install baru / migrasi.
  static const defaultWallets = <String>[
    'Tunai',
    'DANA',
    'ShopeePay',
    'GoPay',
    'OVO',
  ];

  static Future<void> createV3Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS wallets(
        name TEXT PRIMARY KEY,
        balance INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');
    final at = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();
    for (final name in defaultWallets) {
      batch.insert(
        'wallets',
        {'name': name, 'balance': 0, 'created_at': at},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Migrasi v2 -> v3. Transaksi lama otomatis jadi dompet 'Tunai'
  /// lewat nilai DEFAULT kolom baru.
  static Future<void> migrateV2toV3(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(transactions)');
    final hasWallet = cols.any((c) => c['name'] == 'wallet');
    if (!hasWallet) {
      await db.execute(
        "ALTER TABLE transactions ADD COLUMN wallet TEXT NOT NULL DEFAULT 'Tunai'",
      );
    }
    await createV3Tables(db);
  }

  /// Migrasi v4 -> v5: tabel anggaran (kosong, user isi sendiri).
  static Future<void> migrateV4toV5(Database db) async {
    await createV5Tables(db);
  }

  static Future<void> createV5Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS budgets(
        year INTEGER NOT NULL,
        month INTEGER NOT NULL,
        category TEXT NOT NULL,
        amount INTEGER NOT NULL,
        PRIMARY KEY (year, month, category)
      )
    ''');
  }

  /// Migrasi v5 -> v6: tabel rencana (kosong, user isi sendiri).
  static Future<void> migrateV5toV6(Database db) async {
    await createV6Tables(db);
  }

  static Future<void> createV6Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS plans(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount INTEGER NOT NULL,
        date INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_plans_date ON plans(date)',
    );
  }

  /// Migrasi v6 -> v7: bersihkan tabel lama dari fitur mutasi dompet
  /// (sudah tidak dipakai lagi).
  static Future<void> migrateV6toV7(Database db) async {
    await db.execute('DROP TABLE IF EXISTS wallet_entries');
  }

  /// Migrasi v7 -> v8: tabel tagihan (kosong, user isi sendiri).
  static Future<void> migrateV7toV8(Database db) async {
    await createV8Tables(db);
  }

  static Future<void> createV8Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bills(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount INTEGER NOT NULL,
        date INTEGER NOT NULL,
        wallet TEXT NOT NULL DEFAULT 'Tunai',
        note TEXT NOT NULL DEFAULT '',
        paid INTEGER NOT NULL DEFAULT 0,
        paid_at INTEGER,
        txn_id INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_bills_date ON bills(date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_bills_wallet ON bills(wallet)',
    );
  }

  /// Migrasi v8 -> v9: transfer (group_id), transaksi berulang, dan
  /// kategori custom.
  static Future<void> migrateV8toV9(Database db) async {
    await createV9Tables(db);
  }

  static Future<void> createV9Tables(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(transactions)');
    final hasGroup = cols.any((c) => c['name'] == 'group_id');
    if (!hasGroup) {
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN group_id TEXT',
      );
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        category TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        wallet TEXT NOT NULL DEFAULT 'Tunai',
        day INTEGER NOT NULL,
        start_date INTEGER NOT NULL,
        last_run INTEGER,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_categories(
        type TEXT NOT NULL,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        PRIMARY KEY (type, name)
      )
    ''');
  }

  /// Migrasi v3 -> v4. Saldo manual diawali dari angka yang selama
  /// ini tampil (awal + bersih transaksi), supaya tidak ada lompatan.
  static Future<void> migrateV3toV4(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(wallets)');
    final names =
        cols.map((c) => c['name'] as String).toSet();
    if (names.isEmpty) {
      await createV3Tables(db);
      return;
    }
    if (!names.contains('balance')) {
      await db.execute(
        'ALTER TABLE wallets ADD COLUMN balance INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (names.contains('initial')) {
      final wallets = await db.query('wallets');
      for (final w in wallets) {
        final name = w['name'] as String;
        final initial = (w['initial'] as num?)?.toInt() ?? 0;
        final sums = await db.rawQuery(
          'SELECT SUM(CASE WHEN type = ? THEN amount ELSE -amount END) as net '
          'FROM transactions WHERE wallet = ?',
          ['income', name],
        );
        final net = (sums.first['net'] as num?)?.toInt() ?? 0;
        await db.update(
          'wallets',
          {'balance': initial + net},
          where: 'name = ?',
          whereArgs: [name],
        );
      }
    }
  }
}
