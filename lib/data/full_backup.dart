import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// Format backup penuh (JSON) yang mencakup semua tabel, bukan hanya
/// transaksi seperti CSV. Dipakai untuk pindah HP / restore total.
const fullBackupFormat = 'catatan-keuangan/full';
const fullBackupVersion = 1;

/// Urutan tabel aman untuk restore (tanpa foreign key, tapi dibuat
/// eksplisit supaya mudah dibaca).
const fullBackupTables = <String>[
  'wallets',
  'transactions',
  'closings',
  'meta',
  'budgets',
  'plans',
  'bills',
  'recurring',
  'custom_categories',
];

class FullBackupResult {
  const FullBackupResult({required this.rows, required this.createdAt});
  final Map<String, int> rows;
  final DateTime createdAt;
}

/// Susun backup semua tabel jadi teks JSON siap dibagikan/disimpan.
Future<String> buildFullBackup(Database db, {DateTime? now}) async {
  final at = now ?? DateTime.now();
  final tables = <String, List<Map<String, Object?>>>{};
  for (final table in fullBackupTables) {
    tables[table] = await db.query(table);
  }
  return jsonEncode({
    'format': fullBackupFormat,
    'version': fullBackupVersion,
    'created_at': at.toIso8601String(),
    'tables': tables,
  });
}

/// Kembalikan isi backup tanpa menyentuh database, untuk pratinjau.
FullBackupResult previewFullBackup(String text) {
  final decoded = _decode(text);
  final tables = decoded.tables;
  final rows = <String, int>{};
  for (final table in fullBackupTables) {
    final list = tables[table];
    rows[table] = list is List ? list.length : 0;
  }
  return FullBackupResult(rows: rows, createdAt: decoded.createdAt);
}

/// Ganti seluruh isi database dengan isi backup, dalam satu transaksi.
/// Kalau file tidak valid, database tidak berubah sama sekali.
Future<FullBackupResult> restoreFullBackup(
    Database db, String text) async {
  final decoded = _decode(text);
  final tables = decoded.tables;
  final counts = <String, int>{};
  await db.transaction((txn) async {
    for (final table in fullBackupTables) {
      await txn.delete(table);
    }
    for (final table in fullBackupTables) {
      final list = tables[table];
      if (list is! List) {
        counts[table] = 0;
        continue;
      }
      var inserted = 0;
      for (final raw in list) {
        if (raw is! Map) continue;
        await txn.insert(table, Map<String, Object?>.from(raw));
        inserted++;
      }
      counts[table] = inserted;
    }
  });
  return FullBackupResult(rows: counts, createdAt: decoded.createdAt);
}

({Map<String, Object?> tables, DateTime createdAt}) _decode(String text) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    throw const FormatException('File bukan backup JSON yang valid');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Struktur backup tidak dikenali');
  }
  if (decoded['format'] != fullBackupFormat) {
    throw const FormatException('File ini bukan backup Catatan Keuangan');
  }
  final version = decoded['version'];
  if (version is! int || version > fullBackupVersion) {
    throw const FormatException(
        'Versi backup lebih baru dari aplikasi ini');
  }
  final tables = decoded['tables'];
  if (tables is! Map) {
    throw const FormatException('Backup tidak berisi data tabel');
  }
  DateTime createdAt;
  try {
    createdAt = DateTime.parse(decoded['created_at'] as String);
  } catch (_) {
    createdAt = DateTime.fromMillisecondsSinceEpoch(0);
  }
  return (
    tables: Map<String, Object?>.from(tables),
    createdAt: createdAt,
  );
}
