import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/bill.dart';
import '../models/plan.dart';
import '../models/recurring.dart';
import '../models/transaction_item.dart';
import '../models/wallet.dart';

class MonthlySummary {
  const MonthlySummary({
    required this.income,
    required this.expense,
    required this.count,
  });
  final int income;
  final int expense;
  final int count;
  int get balance => income - expense;
}

class CategoryTotal {
  const CategoryTotal(this.category, this.total);
  final String category;
  final int total;
}

class DayTotal {
  const DayTotal(this.date, this.total);
  final DateTime date;
  final int total;
}

class MonthClosing {
  const MonthClosing({
    required this.year,
    required this.month,
    required this.amount,
    required this.closedAt,
  });
  final int year;
  final int month;
  final int amount;
  final DateTime closedAt;
}

class BudgetStatus {
  const BudgetStatus({
    required this.category,
    required this.budget,
    required this.spent,
  });
  final String category;
  final int budget;
  final int spent;

  double get fraction =>
      budget <= 0 ? 0 : spent / budget;
  int get remaining => budget - spent;
}

/// Ringkasan arus satu dompet pada bulan berjalan: total masuk, keluar,
/// dan jumlah catatan. Dipakai kartu dompet di Beranda.
class WalletMonthStat {
  const WalletMonthStat({
    required this.name,
    required this.income,
    required this.expense,
    required this.count,
  });
  final String name;
  final int income;
  final int expense;
  final int count;
  int get net => income - expense;
}

class MonthTotal {
  const MonthTotal({
    required this.year,
    required this.month,
    required this.income,
    required this.expense,
  });
  final int year;
  final int month;
  final int income;
  final int expense;

  int get net => income - expense;
}

/// Proyeksi saldo dompet di akhir bulan tertentu setelah memperhitungkan
/// tagihan belum lunas yang jatuh tempo sampai bulan itu.
class BillProjection {
  const BillProjection({
    required this.wallet,
    required this.year,
    required this.month,
    required this.projected,
  });
  final String wallet;
  final int year;
  final int month;
  final int projected;

  bool get deficit => projected < 0;
}

/// Lapisan akses data tipis. Nanti kalau mau sync online (Firebase/REST),
/// cukup tambah implementasi di sini tanpa mengubah UI.
class TransactionRepository {
  TransactionRepository([AppDatabase? db]) : _dbProvider = db ?? AppDatabase.instance;
  final AppDatabase _dbProvider;

  Future<int> insert(TransactionItem item) async {
    final db = await _dbProvider.database;
    return db.insert('transactions', item.toMap()..remove('id'),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> update(TransactionItem item) async {
    final db = await _dbProvider.database;
    return db.update('transactions', item.toMap()..remove('id'),
        where: 'id = ?', whereArgs: [item.id]);
  }

  /// Hapus transaksi. Kalau transaksi ini bagian dari transfer
  /// ([TransactionItem.groupId]), dua sisinya dihapus sekaligus supaya
  /// saldo dompet tetap seimbang.
  Future<int> delete(int id) async {
    final db = await _dbProvider.database;
    return deleteOf(db, id);
  }

  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<int> deleteOf(Database db, int id) async {
    return db.transaction((txn) async {
      final rows = await txn.query('transactions',
          columns: ['group_id'], where: 'id = ?', whereArgs: [id]);
      if (rows.isNotEmpty) {
        final group = rows.first['group_id'] as String?;
        if (group != null) {
          return txn.delete('transactions',
              where: 'group_id = ?', whereArgs: [group]);
        }
      }
      return txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
    });
  }

  static (int, int) monthRange(int year, int month) {
    final start = DateTime(year, month, 1).millisecondsSinceEpoch;
    final end = DateTime(year, month + 1, 1).millisecondsSinceEpoch;
    return (start, end);
  }

  /// Seluruh transaksi dari paling lama, untuk backup/export.
  /// [wallet] membatasi hanya catatan dompet tersebut.
  Future<List<TransactionItem>> listAll({String? wallet}) async {
    final db = await _dbProvider.database;
    final rows = await db.query(
      'transactions',
      where: wallet == null ? null : 'wallet = ?',
      whereArgs: wallet == null ? null : [wallet],
      orderBy: 'date ASC, id ASC',
    );
    return rows.map(TransactionItem.fromMap).toList();
  }

  /// Total seluruh catatan tanpa filter tanggal, untuk angka
  /// "uang keseluruhan" di kartu ringkasan.
  Future<MonthlySummary> summaryAll() async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery(
      'SELECT type, SUM(amount) as total, COUNT(*) as c '
      'FROM transactions WHERE category != ? GROUP BY type',
      [transferCategory],
    );
    var income = 0;
    var expense = 0;
    var count = 0;
    for (final r in rows) {
      final total = (r['total'] as num?)?.toInt() ?? 0;
      final c = (r['c'] as num?)?.toInt() ?? 0;
      count += c;
      if (r['type'] == 'income') {
        income = total;
      } else {
        expense = total;
      }
    }
    return MonthlySummary(income: income, expense: expense, count: count);
  }

  /// Masukkan hasil import CSV. Baris yang sudah ada persis sama
  /// (tanggal, tipe, nominal, kategori, catatan) dilewati sebagai duplikat.
  Future<({int inserted, int skipped})> importItems(
      List<TransactionItem> items) async {
    final keys = (await listAll()).map(_dedupeKey).toSet();
    final fresh = <TransactionItem>[];
    for (final item in items) {
      if (keys.contains(_dedupeKey(item))) continue;
      keys.add(_dedupeKey(item));
      fresh.add(item);
    }
    if (fresh.isNotEmpty) {
      final db = await _dbProvider.database;
      final batch = db.batch();
      for (final item in fresh) {
        batch.insert('transactions', item.toMap()..remove('id'));
      }
      await batch.commit(noResult: true);
    }
    return (inserted: fresh.length, skipped: items.length - fresh.length);
  }

  String _dedupeKey(TransactionItem t) =>
      '${t.date.millisecondsSinceEpoch}|${t.type.code}|${t.amount}|${t.category}|${t.note}|${t.wallet}';

  // ----- Dompet (sumber dana) -----

  Future<List<Wallet>> listWallets() async {
    final db = await _dbProvider.database;
    final rows = await db.query('wallets', orderBy: 'created_at ASC');
    return rows.map(Wallet.fromMap).toList();
  }

  /// Saldo tiap dompet = uang dompet sampai akhir bulan berjalan.
  /// Catatan bertanggal bulan depan belum ikut (baru masuk saat bulannya
  /// tiba). Dompet tanpa transaksi = 0.
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<List<WalletBalance>> walletBalances(Database db,
      {DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final cutoff =
        DateTime(ref.year, ref.month + 1).millisecondsSinceEpoch;
    final rows = await db.rawQuery(
      'SELECT w.name as name, '
      'COALESCE(SUM(CASE WHEN t.type = ? THEN t.amount ELSE -t.amount END), 0) '
      'as balance '
      'FROM wallets w LEFT JOIN transactions t '
      'ON t.wallet = w.name AND t.date < ? '
      'GROUP BY w.name ORDER BY MIN(w.created_at) ASC',
      ['income', cutoff],
    );
    return rows
        .map((r) => WalletBalance(
              name: r['name'] as String,
              balance: (r['balance'] as num).toInt(),
            ))
        .toList();
  }

  Future<List<WalletBalance>> balances() async {
    final db = await _dbProvider.database;
    return walletBalances(db);
  }

  /// Uang sisa satu dompet (masuk − keluar, tanpa batas bulan).
  static Future<int> walletNetOf(Database db, String wallet) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(CASE WHEN type = ? THEN amount ELSE -amount END), 0) '
      'as net FROM transactions WHERE wallet = ?',
      ['income', wallet],
    );
    return (rows.first['net'] as num).toInt();
  }

  Future<int> walletNet(String wallet) async {
    final db = await _dbProvider.database;
    return walletNetOf(db, wallet);
  }

  /// Uang sisa dompet = rekapan bulan-bulan yang sudah lewat, yaitu
  /// semua transaksi dompet sebelum tanggal [before].
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<int> walletNetBeforeOf(
      Database db, String wallet, DateTime before) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(CASE WHEN type = ? THEN amount ELSE -amount END), 0) '
      'as net FROM transactions WHERE wallet = ? AND date < ?',
      ['income', wallet, before.millisecondsSinceEpoch],
    );
    return (rows.first['net'] as num).toInt();
  }

  Future<int> walletNetBefore(String wallet, DateTime before) async {
    final db = await _dbProvider.database;
    return walletNetBeforeOf(db, wallet, before);
  }

  /// Arus bulan berjalan tiap dompet (masuk, keluar, jumlah catatan).
  /// Semua dompet ikut muncul walau belum ada transaksi di bulan ini.
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<List<WalletMonthStat>> walletMonthStatsOf(Database db,
      {DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final start = DateTime(ref.year, ref.month).millisecondsSinceEpoch;
    final end = DateTime(ref.year, ref.month + 1).millisecondsSinceEpoch;
    final rows = await db.rawQuery(
      'SELECT w.name as name, '
      'COALESCE(SUM(CASE WHEN t.type = ? THEN t.amount ELSE 0 END), 0) '
      'as income, '
      'COALESCE(SUM(CASE WHEN t.type = ? THEN t.amount ELSE 0 END), 0) '
      'as expense, '
      'COUNT(t.id) as count '
      'FROM wallets w LEFT JOIN transactions t '
      'ON t.wallet = w.name AND t.date >= ? AND t.date < ? '
      'AND t.category != ? '
      'GROUP BY w.name ORDER BY MIN(w.created_at) ASC',
      ['income', 'expense', start, end, transferCategory],
    );
    return rows
        .map((r) => WalletMonthStat(
              name: r['name'] as String,
              income: (r['income'] as num).toInt(),
              expense: (r['expense'] as num).toInt(),
              count: (r['count'] as num).toInt(),
            ))
        .toList();
  }

  Future<List<WalletMonthStat>> walletMonthStats() async {
    final db = await _dbProvider.database;
    return walletMonthStatsOf(db);
  }

  /// Tambah dompet. Saldo dihitung otomatis dari transaksinya.
  /// false kalau nama sudah dipakai.
  Future<bool> addWallet(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    final db = await _dbProvider.database;
    final exists = await db.query('wallets',
        where: 'name = ?', whereArgs: [clean]);
    if (exists.isNotEmpty) return false;
    await db.insert('wallets', {
      'name': clean,
      'balance': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    return true;
  }

  /// Ganti nama dompet. Transaksi berlabel lama ikut dipindah supaya
  /// uang sisa dompet ini tidak hilang. false kalau nama baru dipakai.
  Future<bool> renameWallet(String oldName, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return false;
    final db = await _dbProvider.database;
    if (clean != oldName) {
      final exists = await db.query('wallets',
          where: 'name = ?', whereArgs: [clean]);
      if (exists.isNotEmpty) return false;
    }
    await db.transaction((txn) async {
      if (clean == oldName) return;
      await txn.update('wallets', {'name': clean},
          where: 'name = ?', whereArgs: [oldName]);
      await txn.update('transactions', {'wallet': clean},
          where: 'wallet = ?', whereArgs: [oldName]);
    });
    return true;
  }

  /// Hapus dompet. Catatan transaksinya tidak ikut terhapus.
  Future<void> deleteWallet(String name) async {
    final db = await _dbProvider.database;
    await db.delete('wallets', where: 'name = ?', whereArgs: [name]);
  }

  // ----- Transfer antar dompet -----

  /// Pindahkan saldo antar dompet. Membuat sepasang transaksi
  /// (keluar dari [from], masuk ke [to]) dengan [TransactionItem.groupId]
  /// yang sama, jadi saldo dua dompet langsung seimbang dan hapus salah
  /// satu sisi ikut menghapus pasangannya.
  Future<String> transfer({
    required String from,
    required String to,
    required int amount,
    required DateTime date,
    String note = '',
  }) async {
    final db = await _dbProvider.database;
    return transferOf(db,
        from: from, to: to, amount: amount, date: date, note: note);
  }

  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<String> transferOf(
    Database db, {
    required String from,
    required String to,
    required int amount,
    required DateTime date,
    String note = '',
  }) async {
    if (from == to || amount <= 0) {
      throw ArgumentError('transfer butuh dompet berbeda dan nominal > 0');
    }
    final cleanNote = note.trim();
    final prefix = cleanNote.isEmpty ? '' : '$cleanNote · ';
    final group =
        'tr-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(99999)}';
    final at = DateTime(date.year, date.month, date.day);
    await db.transaction((txn) async {
      await txn.insert('transactions', {
        'type': 'expense',
        'amount': amount,
        'category': transferCategory,
        'note': '${prefix}Transfer ke $to',
        'date': at.millisecondsSinceEpoch,
        'wallet': from,
        'group_id': group,
      });
      await txn.insert('transactions', {
        'type': 'income',
        'amount': amount,
        'category': transferCategory,
        'note': '${prefix}Transfer dari $from',
        'date': at.millisecondsSinceEpoch,
        'wallet': to,
        'group_id': group,
      });
    });
    return group;
  }

  // ----- Transaksi berulang -----

  Future<List<RecurringItem>> listRecurring() async {
    final db = await _dbProvider.database;
    final rows = await db.query('recurring',
        orderBy: 'active DESC, day ASC, id ASC');
    return rows.map(RecurringItem.fromMap).toList();
  }

  Future<int> insertRecurring(RecurringItem item) async {
    final db = await _dbProvider.database;
    return db.insert('recurring', item.toMap()..remove('id'));
  }

  Future<int> updateRecurring(RecurringItem item) async {
    final db = await _dbProvider.database;
    return db.update('recurring', item.toMap()..remove('id'),
        where: 'id = ?', whereArgs: [item.id]);
  }

  Future<int> deleteRecurring(int id) async {
    final db = await _dbProvider.database;
    return db.delete('recurring', where: 'id = ?', whereArgs: [id]);
  }

  /// Buat transaksi untuk semua jadwal berulang yang sudah jatuh
  /// (termasuk hari ini) dan belum pernah dibuat. Static supaya bisa
  /// diuji langsung. Mengembalikan jumlah transaksi yang dibuat.
  static Future<int> runDueRecurringOf(Database db,
      {DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final rows =
        await db.query('recurring', where: 'active = 1');
    var created = 0;
    await db.transaction((txn) async {
      for (final row in rows) {
        final item = RecurringItem.fromMap(row);
        final due = item.dueOccurrences(ref);
        for (final (date, rec) in due) {
          await txn.insert('transactions', {
            'type': rec.type.code,
            'amount': rec.amount,
            'category': rec.category,
            'note': rec.note,
            'date': DateTime(date.year, date.month, date.day, 8)
                .millisecondsSinceEpoch,
            'wallet': rec.wallet,
          });
          created++;
        }
        if (due.isNotEmpty) {
          await txn.update(
            'recurring',
            {'last_run': due.last.$1.millisecondsSinceEpoch},
            where: 'id = ?',
            whereArgs: [item.id],
          );
        }
      }
    });
    return created;
  }

  Future<int> runDueRecurring() async {
    final db = await _dbProvider.database;
    return runDueRecurringOf(db);
  }

  // ----- Kategori buatan user -----

  Future<List<String>> customCategories(TxnType type) async {
    final db = await _dbProvider.database;
    return customCategoriesOf(db, type);
  }

  static Future<List<String>> customCategoriesOf(
      Database db, TxnType type) async {
    final rows = await db.query(
      'custom_categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type.code],
      orderBy: 'created_at ASC, name ASC',
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  /// false kalau kosong, sudah ada (bawaan/custom), atau nama terlarang.
  Future<bool> addCustomCategory(TxnType type, String name) async {
    final db = await _dbProvider.database;
    return addCustomCategoryOf(db, type, name);
  }

  static Future<bool> addCustomCategoryOf(
      Database db, TxnType type, String name) async {
    final clean = name.trim();
    if (clean.isEmpty || clean == transferCategory) return false;
    final builtin =
        type == TxnType.income ? incomeCategories : expenseCategories;
    if (builtin.any(
        (c) => c.name.toLowerCase() == clean.toLowerCase())) {
      return false;
    }
    final existing = await customCategoriesOf(db, type);
    if (existing.any((e) => e.toLowerCase() == clean.toLowerCase())) {
      return false;
    }
    await db.insert(
      'custom_categories',
      {
        'type': type.code,
        'name': clean,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return true;
  }

  Future<void> deleteCustomCategory(TxnType type, String name) async {
    final db = await _dbProvider.database;
    await deleteCustomCategoryOf(db, type, name);
  }

  static Future<void> deleteCustomCategoryOf(
      Database db, TxnType type, String name) async {
    await db.delete('custom_categories',
        where: 'type = ? AND name = ?', whereArgs: [type.code, name]);
  }

  // ----- Rencana masa depan -----

  Future<List<PlanItem>> listPlans() async {
    final db = await _dbProvider.database;
    final rows = await db.query('plans', orderBy: 'date ASC, id ASC');
    return rows.map(PlanItem.fromMap).toList();
  }

  Future<int> insertPlan(PlanItem item) async {
    final db = await _dbProvider.database;
    return db.insert('plans', item.toMap()..remove('id'));
  }

  Future<int> updatePlan(PlanItem item) async {
    final db = await _dbProvider.database;
    return db.update('plans', item.toMap()..remove('id'),
        where: 'id = ?', whereArgs: [item.id]);
  }

  Future<int> deletePlan(int id) async {
    final db = await _dbProvider.database;
    return db.delete('plans', where: 'id = ?', whereArgs: [id]);
  }

  /// Rencana yang waktunya hari ini atau besok (H dan H-1).
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<List<PlanItem>> duePlans(Database db,
      {DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final limit = today.add(const Duration(days: 2));
    final rows = await db.query(
      'plans',
      where: 'date >= ? AND date < ?',
      whereArgs: [
        today.millisecondsSinceEpoch,
        limit.millisecondsSinceEpoch,
      ],
      orderBy: 'date ASC',
    );
    return rows.map(PlanItem.fromMap).toList();
  }

  Future<List<PlanItem>> duePlansNow() async {
    final db = await _dbProvider.database;
    return duePlans(db);
  }

  // ----- Tagihan (kewajiban bayar per dompet) -----

  /// Daftar tagihan, urut jatuh tempo. [wallet] membatasi per dompet.
  Future<List<Bill>> listBills({String? wallet}) async {
    final db = await _dbProvider.database;
    final rows = await db.query(
      'bills',
      where: wallet == null ? null : 'wallet = ?',
      whereArgs: wallet == null ? null : [wallet],
      orderBy: 'date ASC, id ASC',
    );
    return rows.map(Bill.fromMap).toList();
  }

  Future<int> insertBill(Bill item) async {
    final db = await _dbProvider.database;
    return db.insert('bills', item.toMap()..remove('id'));
  }

  Future<int> updateBill(Bill item) async {
    final db = await _dbProvider.database;
    return db.update('bills', item.toMap()..remove('id'),
        where: 'id = ?', whereArgs: [item.id]);
  }

  Future<int> deleteBill(int id) async {
    final db = await _dbProvider.database;
    return db.delete('bills', where: 'id = ?', whereArgs: [id]);
  }

  /// Total tagihan yang belum lunas. [wallet] membatasi per dompet.
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<int> unpaidTotalOf(Database db, {String? wallet}) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) as total FROM bills '
      'WHERE paid = 0${wallet == null ? '' : ' AND wallet = ?'}',
      wallet == null ? null : [wallet],
    );
    return (rows.first['total'] as num).toInt();
  }

  Future<int> unpaidTotal({String? wallet}) async {
    final db = await _dbProvider.database;
    return unpaidTotalOf(db, wallet: wallet);
  }

  /// Apakah [date] jatuh pada bulan depan atau lebih (sesuai [now]).
  /// Dipakai untuk menawarkan konversi transaksi jadi tagihan.
  static bool isNextMonthOrLater(DateTime date, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final startOfNextMonth = DateTime(ref.year, ref.month + 1);
    return !date.isBefore(startOfNextMonth);
  }

  /// Pindahkan sebuah transaksi jadi tagihan: buat catatan tagihan
  /// (belum lunas) lalu hapus transaksinya supaya tidak terhitung dobel.
  /// Mengembalikan id tagihan baru.
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<int> convertToBillOf(Database db, TransactionItem item) async {
    if (item.id == null) {
      throw ArgumentError('transaksi tanpa id tidak bisa dipindah');
    }
    final rawTitle =
        item.note.trim().isNotEmpty ? item.note.trim() : item.category;
    final title =
        rawTitle.length > 30 ? rawTitle.substring(0, 30) : rawTitle;
    return db.transaction((txn) async {
      final billId = await txn.insert('bills', {
        'title': title,
        'amount': item.amount,
        'date': DateTime(item.date.year, item.date.month, item.date.day)
            .millisecondsSinceEpoch,
        'wallet': item.wallet,
        'note': item.category,
        'paid': 0,
      });
      await txn.delete('transactions',
          where: 'id = ?', whereArgs: [item.id]);
      return billId;
    });
  }

  Future<int> convertToBill(TransactionItem item) async {
    final db = await _dbProvider.database;
    return convertToBillOf(db, item);
  }

  /// Tandai tagihan lunas: buat transaksi pengeluaran (kategori 'Tagihan',
  /// dompet sesuai tagihan, tanggal = jatuh tempo) lalu simpan tautannya.
  Future<void> markBillPaid(Bill bill, {DateTime? now}) async {
    final db = await _dbProvider.database;
    await markBillPaidOf(db, bill, now: now);
  }

  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<void> markBillPaidOf(Database db, Bill bill,
      {DateTime? now}) async {
    if (bill.id == null || bill.paid) return;
    final at = now ?? DateTime.now();
    await db.transaction((txn) async {
      final txnId = await txn.insert('transactions', {
        'type': 'expense',
        'amount': bill.amount,
        'category': 'Tagihan',
        'note': bill.title,
        'date': DateTime(bill.date.year, bill.date.month, bill.date.day,
                at.hour, at.minute)
            .millisecondsSinceEpoch,
        'wallet': bill.wallet,
      });
      await txn.update(
        'bills',
        {
          'paid': 1,
          'paid_at': at.millisecondsSinceEpoch,
          'txn_id': txnId,
        },
        where: 'id = ?',
        whereArgs: [bill.id],
      );
    });
  }

  /// Batalkan lunas: hapus transaksi hasilnya lalu reset status tagihan.
  Future<void> unmarkBillPaid(Bill bill) async {
    final db = await _dbProvider.database;
    await unmarkBillPaidOf(db, bill);
  }

  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<void> unmarkBillPaidOf(Database db, Bill bill) async {
    if (bill.id == null || !bill.paid) return;
    await db.transaction((txn) async {
      if (bill.txnId != null) {
        await txn.delete('transactions',
            where: 'id = ?', whereArgs: [bill.txnId]);
      }
      await txn.update(
        'bills',
        {'paid': 0, 'paid_at': null, 'txn_id': null},
        where: 'id = ?',
        whereArgs: [bill.id],
      );
    });
  }

  /// Proyeksi saldo per dompet untuk tiap bulan yang punya tagihan belum
  /// lunas: net transaksi dompet sampai akhir bulan itu dikurangi total
  /// tagihan belum lunas dompet itu yang jatuh tempo sampai bulan itu.
  /// Pasangan dengan [BillProjection.deficit] untuk peringatan.
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<List<BillProjection>> billProjections(Database db) async {
    final rows = await db.query('bills', where: 'paid = 0');
    if (rows.isEmpty) return const [];
    final bills = rows.map(Bill.fromMap).toList();

    final months = <String, (String, int, int)>{};
    for (final b in bills) {
      months['${b.wallet}|${b.date.year}-${b.date.month}'] =
          (b.wallet, b.date.year, b.date.month);
    }

    final out = <BillProjection>[];
    for (final m in months.values) {
      final (wallet, year, month) = m;
      final monthEnd = DateTime(year, month + 1, 1).millisecondsSinceEpoch;
      final tx = await db.rawQuery(
        'SELECT COALESCE(SUM(CASE WHEN type = ? THEN amount ELSE -amount END), 0) '
        'as net FROM transactions WHERE wallet = ? AND date < ?',
        ['income', wallet, monthEnd],
      );
      var projected = (tx.first['net'] as num).toInt();
      for (final b in bills) {
        if (b.wallet != wallet) continue;
        if (b.date.millisecondsSinceEpoch >= monthEnd) continue;
        projected -= b.amount;
      }
      out.add(BillProjection(
        wallet: wallet,
        year: year,
        month: month,
        projected: projected,
      ));
    }
    out.sort((a, b) {
      final byMonth = (a.year * 100 + a.month).compareTo(b.year * 100 + b.month);
      if (byMonth != 0) return byMonth;
      return a.wallet.compareTo(b.wallet);
    });
    return out;
  }

  Future<List<BillProjection>> projections() async {
    final db = await _dbProvider.database;
    return billProjections(db);
  }

  // ----- Anggaran bulanan -----

  /// Status anggaran per kategori: target vs realisasi belanja.
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<List<BudgetStatus>> budgetStatus(
      Database db, int year, int month) async {
    final (start, end) = monthRange(year, month);
    final rows = await db.rawQuery(
      'SELECT b.category as category, b.amount as budget, '
      'COALESCE((SELECT SUM(t.amount) FROM transactions t '
      "WHERE t.type = 'expense' AND t.category = b.category "
      'AND t.date >= ? AND t.date < ?), 0) as spent '
      'FROM budgets b WHERE b.year = ? AND b.month = ? '
      'ORDER BY spent DESC',
      [start, end, year, month],
    );
    return rows
        .map((r) => BudgetStatus(
              category: r['category'] as String,
              budget: (r['budget'] as num).toInt(),
              spent: (r['spent'] as num).toInt(),
            ))
        .toList();
  }

  /// Total masuk/keluar [count] bulan terakhir (termasuk bulan ini).
  /// Static + parameter [db] supaya bisa diuji langsung.
  static Future<List<MonthTotal>> monthlyTrend(
    Database db, {
    int count = 6,
    DateTime? now,
    String? wallet,
  }) async {
    final ref = now ?? DateTime.now();
    final out = <MonthTotal>[];
    for (var i = count - 1; i >= 0; i--) {
      final d = DateTime(ref.year, ref.month - i);
      final (start, end) = monthRange(d.year, d.month);
      final rows = await db.rawQuery(
        'SELECT type, SUM(amount) as total FROM transactions '
        'WHERE date >= ? AND date < ? AND category != ?'
        '${wallet == null ? '' : ' AND wallet = ?'} GROUP BY type',
        [start, end, transferCategory, ?wallet],
      );
      var income = 0;
      var expense = 0;
      for (final r in rows) {
        final total = (r['total'] as num?)?.toInt() ?? 0;
        if (r['type'] == 'income') {
          income = total;
        } else {
          expense = total;
        }
      }
      out.add(MonthTotal(
          year: d.year, month: d.month, income: income, expense: expense));
    }
    return out;
  }

  Future<List<MonthTotal>> trend({int count = 6, String? wallet}) async {
    final db = await _dbProvider.database;
    return monthlyTrend(db, count: count, wallet: wallet);
  }

  Future<List<BudgetStatus>> budgets(int year, int month) async {
    final db = await _dbProvider.database;
    return budgetStatus(db, year, month);
  }

  /// Pasang/ubah target. amount <= 0 berarti hapus target.
  Future<void> setBudget(
      int year, int month, String category, int amount) async {
    final db = await _dbProvider.database;
    if (amount <= 0) {
      await db.delete('budgets',
          where: 'year = ? AND month = ? AND category = ?',
          whereArgs: [year, month, category]);
      return;
    }
    await db.insert(
      'budgets',
      {
        'year': year,
        'month': month,
        'category': category,
        'amount': amount,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Salin anggaran bulan lalu ke bulan ini (yang belum punya target
  /// tidak ditimpa).
  Future<int> copyBudgetsFromPrevious(int year, int month) async {
    final prev = DateTime(year, month - 1);
    final db = await _dbProvider.database;
    final rows = await db.query('budgets',
        where: 'year = ? AND month = ?',
        whereArgs: [prev.year, prev.month]);
    var copied = 0;
    final batch = db.batch();
    for (final r in rows) {
      batch.insert(
        'budgets',
        {
          'year': year,
          'month': month,
          'category': r['category'],
          'amount': r['amount'],
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      copied++;
    }
    await batch.commit(noResult: true);
    return copied;
  }

  // ----- Sistem tutup bulan -----

  /// Total keseluruhan = tabungan hasil tutup bulan saja.
  /// Bulan yang masih terbuka belum ikut; sisanya masuk total
  /// saat bulan itu ditutup otomatis.
  Future<int> savingsTotal() async {
    final db = await _dbProvider.database;
    final meta = await db.query('meta',
        where: 'key = ?', whereArgs: ['savings_total']);
    return meta.isEmpty ? 0 : (meta.first['value'] as num).toInt();
  }

  /// Tutup otomatis semua bulan yang sudah lewat dan belum ditutup.
  /// Dipanggil setiap aplikasi dibuka. Static + parameter [db] supaya
  /// bisa diuji langsung. Mengembalikan rincian bulan yang ditutup.
  static Future<({int count, int moved, List<MonthClosing> closed})>
      autoCloseElapsedMonths(
    Database db, {
    DateTime? now,
  }) async {
    final ref = now ?? DateTime.now();
    final ys = ref.year.toString();
    final ms = ref.month.toString().padLeft(2, '0');
    final rows = await db.rawQuery(
      "SELECT y, m, net FROM ("
      "SELECT strftime('%Y', date / 1000, 'unixepoch') as y, "
      "strftime('%m', date / 1000, 'unixepoch') as m, "
      'SUM(CASE WHEN type = ? THEN amount ELSE -amount END) as net '
      'FROM transactions GROUP BY y, m) '
      'WHERE (y < ? OR (y = ? AND m < ?)) '
      'AND NOT EXISTS (SELECT 1 FROM closings c '
      'WHERE c.year = CAST(y AS INTEGER) '
      'AND c.month = CAST(m AS INTEGER))',
      ['income', ys, ys, ms],
    );
    if (rows.isEmpty) {
      return (count: 0, moved: 0, closed: const <MonthClosing>[]);
    }
    final at = DateTime.now().millisecondsSinceEpoch;
    var moved = 0;
    final closed = <MonthClosing>[];
    final batch = db.batch();
    for (final r in rows) {
      final net = (r['net'] as num?)?.toInt() ?? 0;
      moved += net;
      final y = int.parse(r['y'] as String);
      final m = int.parse(r['m'] as String);
      closed.add(MonthClosing(
          year: y,
          month: m,
          amount: net,
          closedAt: DateTime.fromMillisecondsSinceEpoch(at)));
      batch.insert('closings', {
        'year': y,
        'month': m,
        'amount': net,
        'closed_at': at,
      });
    }
    await batch.commit(noResult: true);
    final meta = await db.query('meta',
        where: 'key = ?', whereArgs: ['savings_total']);
    final base =
        meta.isEmpty ? 0 : (meta.first['value'] as num).toInt();
    await db.insert(
      'meta',
      {'key': 'savings_total', 'value': base + moved},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return (count: rows.length, moved: moved, closed: closed);
  }

  /// Wrapper instance untuk tutup otomatis (dipakai layar utama).
  Future<({int count, int moved, List<MonthClosing> closed})>
      autoCloseElapsed() async {
    final db = await _dbProvider.database;
    return autoCloseElapsedMonths(db);
  }

  Future<MonthClosing?> closingFor(int year, int month) async {
    final db = await _dbProvider.database;
    final rows = await db.query('closings',
        where: 'year = ? AND month = ?', whereArgs: [year, month]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return MonthClosing(
      year: r['year'] as int,
      month: r['month'] as int,
      amount: (r['amount'] as num).toInt(),
      closedAt:
          DateTime.fromMillisecondsSinceEpoch(r['closed_at'] as int),
    );
  }

  /// Static untuk uji. Lihat [listByMonth].
  static Future<List<TransactionItem>> listByMonthOf(
      Database db, int year, int month, {String? wallet}) async {
    final (start, end) = monthRange(year, month);
    final rows = await db.query(
      'transactions',
      where: 'date >= ? AND date < ?${wallet == null ? '' : ' AND wallet = ?'}',
      whereArgs: [start, end, ?wallet],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(TransactionItem.fromMap).toList();
  }

  Future<List<TransactionItem>> listByMonth(int year, int month,
      {String? wallet}) async {
    final db = await _dbProvider.database;
    return listByMonthOf(db, year, month, wallet: wallet);
  }

  /// Urutan menaik (tertua dulu) untuk laporan/backup.
  Future<List<TransactionItem>> listByRange(
      DateTime start, DateTime end,
      {String? wallet}) async {
    final db = await _dbProvider.database;
    final rows = await db.query(
      'transactions',
      where: 'date >= ? AND date < ?${wallet == null ? '' : ' AND wallet = ?'}',
      whereArgs: [
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        ?wallet,
      ],
      orderBy: 'date ASC, id ASC',
    );
    return rows.map(TransactionItem.fromMap).toList();
  }

  Future<MonthlySummary> summaryByMonth(int year, int month,
      {String? wallet}) async {
    final (start, end) = monthRange(year, month);
    return summaryByRange(
      DateTime.fromMillisecondsSinceEpoch(start),
      DateTime.fromMillisecondsSinceEpoch(end),
      wallet: wallet,
    );
  }

  /// Static untuk uji. Lihat [summaryByRange].
  static Future<MonthlySummary> summaryByRangeOf(
      Database db, DateTime start, DateTime end,
      {String? wallet}) async {
    final rows = await db.rawQuery(
      'SELECT type, SUM(amount) as total, COUNT(*) as c '
      'FROM transactions WHERE date >= ? AND date < ? AND category != ?'
      '${wallet == null ? '' : ' AND wallet = ?'} GROUP BY type',
      [
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        transferCategory,
        ?wallet,
      ],
    );
    var income = 0;
    var expense = 0;
    var count = 0;
    for (final r in rows) {
      final total = (r['total'] as num?)?.toInt() ?? 0;
      final c = (r['c'] as num?)?.toInt() ?? 0;
      count += c;
      if (r['type'] == 'income') {
        income = total;
      } else {
        expense = total;
      }
    }
    return MonthlySummary(income: income, expense: expense, count: count);
  }

  Future<MonthlySummary> summaryByRange(DateTime start, DateTime end,
      {String? wallet}) async {
    final db = await _dbProvider.database;
    return summaryByRangeOf(db, start, end, wallet: wallet);
  }

  Future<List<CategoryTotal>> expenseByCategory(int year, int month,
      {String? wallet}) async {
    final (start, end) = monthRange(year, month);
    return expenseByCategoryRange(
      DateTime.fromMillisecondsSinceEpoch(start),
      DateTime.fromMillisecondsSinceEpoch(end),
      wallet: wallet,
    );
  }

  Future<List<CategoryTotal>> expenseByCategoryRange(
      DateTime start, DateTime end,
      {String? wallet}) async {
    final db = await _dbProvider.database;
    return expenseByCategoryRangeOf(db, start, end, wallet: wallet);
  }

  static Future<List<CategoryTotal>> expenseByCategoryRangeOf(
      Database db, DateTime start, DateTime end,
      {String? wallet}) async {
    final rows = await db.rawQuery(
      'SELECT category, SUM(amount) as total FROM transactions '
      'WHERE type = ? AND date >= ? AND date < ? AND category != ?'
      '${wallet == null ? '' : ' AND wallet = ?'} '
      'GROUP BY category ORDER BY total DESC',
      [
        'expense',
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        transferCategory,
        ?wallet,
      ],
    );
    return rows
        .map((r) => CategoryTotal(
              r['category'] as String? ?? 'Lainnya',
              (r['total'] as num?)?.toInt() ?? 0,
            ))
        .toList();
  }

  /// Total transaksi per hari dalam rentang [start] (inklusif) s.d.
  /// [end] (eksklusif) untuk tipe tertentu. Hari tanpa transaksi diisi 0
  /// supaya diagram selalu 7 batang penuh.
  Future<List<DayTotal>> totalsByDay(
      TxnType type, DateTime start, DateTime end,
      {String? wallet}) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery(
      'SELECT amount, date FROM transactions '
      'WHERE type = ? AND date >= ? AND date < ? AND category != ?'
      '${wallet == null ? '' : ' AND wallet = ?'}',
      [
        type.code,
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        transferCategory,
        ?wallet,
      ],
    );
    final totals = <DateTime, int>{};
    DateTime day = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    while (day.isBefore(last)) {
      totals[day] = 0;
      day = day.add(const Duration(days: 1));
    }
    for (final r in rows) {
      final d = DateTime.fromMillisecondsSinceEpoch(r['date'] as int);
      final key = DateTime(d.year, d.month, d.day);
      totals[key] = (totals[key] ?? 0) + ((r['amount'] as num).toInt());
    }
    final sorted = totals.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return sorted.map((e) => DayTotal(e.key, e.value)).toList();
  }
}
