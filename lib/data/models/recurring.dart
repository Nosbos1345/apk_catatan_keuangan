import 'transaction_item.dart';

/// Transaksi berulang bulanan (gaji, kos, langganan, cicilan).
/// Aplikasi membuat transaksi otomatis saat jadwalnya tiba; [lastRun]
/// mencegah satu jadwal tercatat dua kali.
class RecurringItem {
  RecurringItem({
    this.id,
    required this.type,
    required this.amount,
    required this.category,
    required this.day,
    required this.startDate,
    this.note = '',
    this.wallet = 'Tunai',
    this.lastRun,
    this.active = true,
  });

  final int? id;
  final TxnType type;
  final int amount;
  final String category;

  /// Tanggal tiap bulan (1–31, otomatis dipotong ke akhir bulan pendek).
  final int day;
  final DateTime startDate;
  final String note;
  final String wallet;

  /// Tanggal transaksi terakhir yang sudah dibuat otomatis.
  final DateTime? lastRun;
  final bool active;

  String get label => note.trim().isNotEmpty ? note.trim() : category;

  /// Jadwal berikutnya setelah [after] (default hari ini), atau null
  /// kalau transaksi berulang sudah nonaktif.
  DateTime? nextDue({DateTime? after}) {
    if (!active) return null;
    final ref = after ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    var cursor = lastRun == null
        ? DateTime(startDate.year, startDate.month)
        : DateTime(lastRun!.year, lastRun!.month);
    // Kalau belum pernah jalan, mulai dari bulan startDate.
    for (var i = 0; i < 240; i++) {
      final date = _clampDay(cursor.year, cursor.month, day);
      final notBeforeStart = !date.isBefore(
          DateTime(startDate.year, startDate.month, startDate.day));
      final alreadyRun = lastRun != null && !date.isAfter(lastRun!);
      if (notBeforeStart && !alreadyRun && !date.isBefore(today)) {
        return date;
      }
      cursor = DateTime(cursor.year, cursor.month + 1);
      if (cursor.isAfter(DateTime(today.year + 20))) break;
    }
    return null;
  }

  /// Transaksi yang harus dibuat untuk semua jadwal yang sudah lewat
  /// atau jatuh hari ini, beserta tanggal jadwalnya.
  List<(DateTime, RecurringItem)> dueOccurrences(DateTime now) {
    if (!active) return const [];
    final today = DateTime(now.year, now.month, now.day);
    final out = <(DateTime, RecurringItem)>[];
    var cursor = lastRun == null
        ? DateTime(startDate.year, startDate.month)
        : DateTime(lastRun!.year, lastRun!.month);
    for (var i = 0; i < 240; i++) {
      final date = _clampDay(cursor.year, cursor.month, day);
      final notBeforeStart = !date.isBefore(
          DateTime(startDate.year, startDate.month, startDate.day));
      final alreadyRun = lastRun != null && !date.isAfter(lastRun!);
      if (notBeforeStart && !alreadyRun) {
        if (date.isAfter(today)) break;
        out.add((date, this));
      }
      cursor = DateTime(cursor.year, cursor.month + 1);
      if (cursor.isAfter(today)) break;
    }
    return out;
  }

  static DateTime _clampDay(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.code,
        'amount': amount,
        'category': category,
        'note': note,
        'wallet': wallet,
        'day': day,
        'start_date': DateTime(startDate.year, startDate.month, startDate.day)
            .millisecondsSinceEpoch,
        'last_run': lastRun?.millisecondsSinceEpoch,
        'active': active ? 1 : 0,
      };

  factory RecurringItem.fromMap(Map<String, Object?> map) {
    final last = map['last_run'] as int?;
    return RecurringItem(
      id: map['id'] as int?,
      type: TxnTypeX.fromCode(map['type'] as String),
      amount: (map['amount'] as num?)?.toInt() ?? 0,
      category: map['category'] as String? ?? 'Lainnya',
      note: map['note'] as String? ?? '',
      wallet: map['wallet'] as String? ?? 'Tunai',
      day: (map['day'] as num?)?.toInt() ?? 1,
      startDate: DateTime.fromMillisecondsSinceEpoch(
          map['start_date'] as int),
      lastRun: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
      active: ((map['active'] as num?)?.toInt() ?? 1) == 1,
    );
  }

  RecurringItem copyWith({
    int? id,
    TxnType? type,
    int? amount,
    String? category,
    int? day,
    DateTime? startDate,
    String? note,
    String? wallet,
    DateTime? lastRun,
    bool? active,
  }) =>
      RecurringItem(
        id: id ?? this.id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        day: day ?? this.day,
        startDate: startDate ?? this.startDate,
        note: note ?? this.note,
        wallet: wallet ?? this.wallet,
        lastRun: lastRun ?? this.lastRun,
        active: active ?? this.active,
      );
}
