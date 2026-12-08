class PlanItem {
  PlanItem({
    this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.note = '',
  });

  final int? id;
  final String title;
  final int amount;
  final DateTime date;
  final String note;

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'amount': amount,
        'date': DateTime(date.year, date.month, date.day)
            .millisecondsSinceEpoch,
        'note': note,
      };

  factory PlanItem.fromMap(Map<String, Object?> map) {
    return PlanItem(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '',
      amount: (map['amount'] as num?)?.toInt() ?? 0,
      date: DateTime.fromMillisecondsSinceEpoch(map['date'] as int),
      note: map['note'] as String? ?? '',
    );
  }
}
