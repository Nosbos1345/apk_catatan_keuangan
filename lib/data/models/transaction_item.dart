import 'package:flutter/material.dart';

enum TxnType { income, expense }

extension TxnTypeX on TxnType {
  String get code => this == TxnType.income ? 'income' : 'expense';

  static TxnType fromCode(String code) =>
      code == 'income' ? TxnType.income : TxnType.expense;
}

/// Kategori bawaan. Struktur dibuat sederhana (String + metadata di
/// [CategoryMeta]) supaya gampang dikembangkan: tambah kategori baru
/// tinggal tambah entry di [expenseCategories] / [incomeCategories].
class CategoryMeta {
  const CategoryMeta(this.name, this.icon, this.color);
  final String name;
  final IconData icon;
  final Color color;
}

const expenseCategories = <CategoryMeta>[
  CategoryMeta('Makan', Icons.restaurant_outlined, Color(0xFF9A5F4C)),
  CategoryMeta('Transport', Icons.directions_bus_outlined, Color(0xFF5F7585)),
  CategoryMeta('Belanja', Icons.shopping_bag_outlined, Color(0xFF6E6A7E)),
  CategoryMeta('Tagihan', Icons.receipt_long_outlined, Color(0xFF97814F)),
  CategoryMeta('Hiburan', Icons.movie_outlined, Color(0xFF9A7386)),
  CategoryMeta('Kesehatan', Icons.favorite_border, Color(0xFF8F5A5E)),
  CategoryMeta('Pendidikan', Icons.school_outlined, Color(0xFF5F6F61)),
  CategoryMeta('Lainnya', Icons.category_outlined, Color(0xFF7C7F7A)),
];

const incomeCategories = <CategoryMeta>[
  CategoryMeta('Gaji', Icons.work_outline, Color(0xFF5F6F61)),
  CategoryMeta('Usaha', Icons.store_outlined, Color(0xFF5F7585)),
  CategoryMeta('Hadiah', Icons.card_giftcard_outlined, Color(0xFF9A7386)),
  CategoryMeta('Lainnya', Icons.category_outlined, Color(0xFF7C7F7A)),
];

/// Kategori khusus untuk pasangan transaksi transfer antar dompet.
/// Transaksi berkategori ini tidak dihitung sebagai pemasukan/pengeluaran
/// di ringkasan, grafik, maupun anggaran (hanya memindahkan saldo).
const transferCategory = 'Transfer';

CategoryMeta categoryMetaOf(TxnType type, String name) {
  if (name == transferCategory) {
    return const CategoryMeta(
        transferCategory, Icons.swap_horiz, Color(0xFF5F7585));
  }
  final list = type == TxnType.income ? incomeCategories : expenseCategories;
  return list.firstWhere(
    (e) => e.name == name,
    orElse: () => list.last,
  );
}

class TransactionItem {
  TransactionItem({
    this.id,
    required this.type,
    required this.amount,
    required this.category,
    required this.date,
    this.note = '',
    this.wallet = 'Tunai',
    this.groupId,
  });

  final int? id;
  final TxnType type;
  final int amount; // rupiah, tanpa desimal
  final String category;
  final DateTime date;
  final String note;
  final String wallet;

  /// Penanda pasangan transaksi (mis. dua sisi transfer antar dompet).
  /// null untuk transaksi biasa.
  final String? groupId;

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.code,
        'amount': amount,
        'category': category,
        'note': note,
        'date': date.millisecondsSinceEpoch,
        'wallet': wallet,
        'group_id': groupId,
      };

  factory TransactionItem.fromMap(Map<String, Object?> map) {
    return TransactionItem(
      id: map['id'] as int?,
      type: TxnTypeX.fromCode(map['type'] as String),
      amount: (map['amount'] as num).toInt(),
      category: map['category'] as String? ?? 'Lainnya',
      note: map['note'] as String? ?? '',
      date: DateTime.fromMillisecondsSinceEpoch(map['date'] as int),
      wallet: map['wallet'] as String? ?? 'Tunai',
      groupId: map['group_id'] as String?,
    );
  }
}
