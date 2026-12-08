/// Tagihan: kewajiban bayar per dompet dengan jatuh tempo.
/// Terpisah dari Rencana (target/tujuan) dan dari transaksi biasa.
/// Tagihan tidak mengubah saldo sampai ditandai lunas; saat lunas
/// barulah dibuatkan transaksi pengeluaran (lihat repositori).
class Bill {
  Bill({
    this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.wallet = 'Tunai',
    this.note = '',
    this.paid = false,
    this.paidAt,
    this.txnId,
  });

  final int? id;
  final String title;
  final int amount;

  /// Jatuh tempo (tanpa jam).
  final DateTime date;
  final String wallet;
  final String note;
  final bool paid;

  /// Kapan ditandai lunas.
  final DateTime? paidAt;

  /// Id transaksi pengeluaran yang dibuat saat ditandai lunas.
  final int? txnId;

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'amount': amount,
        'date': DateTime(date.year, date.month, date.day)
            .millisecondsSinceEpoch,
        'wallet': wallet,
        'note': note,
        'paid': paid ? 1 : 0,
        'paid_at': paidAt?.millisecondsSinceEpoch,
        'txn_id': txnId,
      };

  factory Bill.fromMap(Map<String, Object?> map) {
    final paidAt = map['paid_at'] as int?;
    return Bill(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '',
      amount: (map['amount'] as num?)?.toInt() ?? 0,
      date: DateTime.fromMillisecondsSinceEpoch(map['date'] as int),
      wallet: map['wallet'] as String? ?? 'Tunai',
      note: map['note'] as String? ?? '',
      paid: ((map['paid'] as num?)?.toInt() ?? 0) == 1,
      paidAt:
          paidAt == null ? null : DateTime.fromMillisecondsSinceEpoch(paidAt),
      txnId: (map['txn_id'] as num?)?.toInt(),
    );
  }

  Bill copyWith({
    bool? paid,
    DateTime? paidAt,
    int? txnId,
  }) =>
      Bill(
        id: id,
        title: title,
        amount: amount,
        date: date,
        wallet: wallet,
        note: note,
        paid: paid ?? this.paid,
        paidAt: paidAt ?? this.paidAt,
        txnId: txnId ?? this.txnId,
      );
}
