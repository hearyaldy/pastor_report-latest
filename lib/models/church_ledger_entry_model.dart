import 'package:cloud_firestore/cloud_firestore.dart';

/// credit = income collected (tithe, offering, ...), debit = expense paid out.
enum LedgerTransactionType { credit, debit }

/// Fixed category vocabulary for ledger entries. `custom` pairs with
/// [ChurchLedgerEntry.customCategoryLabel] for anything not covered below.
enum LedgerCategory {
  // Credit (income) categories
  tithe,
  offering,
  specialOffering,
  otherIncome,
  // Debit (expense) categories
  utilities,
  salary,
  maintenance,
  otherExpense,
  // Either
  custom,
}

LedgerCategory ledgerCategoryFromName(String? name) {
  return LedgerCategory.values.firstWhere(
    (c) => c.name == name,
    orElse: () => LedgerCategory.custom,
  );
}

LedgerTransactionType ledgerTransactionTypeFromName(String? name) {
  return LedgerTransactionType.values.firstWhere(
    (t) => t.name == name,
    orElse: () => LedgerTransactionType.credit,
  );
}

/// A single Sabbath/day transaction recorded by a church treasurer.
///
/// Deliberately has no `missionId` field: unlike [FinancialReport], ledger
/// detail must never be aggregable at mission level, only at church/district.
class ChurchLedgerEntry {
  final String id;
  final String churchId;
  final String? districtId;
  final DateTime date;
  final LedgerTransactionType type;
  final LedgerCategory category;
  final String? customCategoryLabel;
  final double amount;
  final String? note;
  final String submittedBy;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? editedBy;

  ChurchLedgerEntry({
    required this.id,
    required this.churchId,
    this.districtId,
    required this.date,
    required this.type,
    required this.category,
    this.customCategoryLabel,
    required this.amount,
    this.note,
    required this.submittedBy,
    required this.createdAt,
    this.updatedAt,
    this.editedBy,
  });

  /// Signed amount for running-balance and net totals: income adds,
  /// expense subtracts.
  double get signedAmount =>
      type == LedgerTransactionType.credit ? amount : -amount;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'churchId': churchId,
      'districtId': districtId,
      'date': Timestamp.fromDate(date),
      'type': type.name,
      'category': category.name,
      'customCategoryLabel': customCategoryLabel,
      'amount': amount,
      'note': note,
      'submittedBy': submittedBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': updatedAt != null ? Timestamp.fromDate(updatedAt!) : null,
      'editedBy': editedBy,
    };
  }

  factory ChurchLedgerEntry.fromMap(Map<String, dynamic> map) {
    return ChurchLedgerEntry(
      id: map['id'] ?? '',
      churchId: map['churchId'] ?? '',
      districtId: map['districtId'],
      date: (map['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      type: ledgerTransactionTypeFromName(map['type'] as String?),
      category: ledgerCategoryFromName(map['category'] as String?),
      customCategoryLabel: map['customCategoryLabel'] as String?,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      note: map['note'] as String?,
      submittedBy: map['submittedBy'] ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
      editedBy: map['editedBy'] as String?,
    );
  }

  factory ChurchLedgerEntry.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ChurchLedgerEntry.fromMap(data);
  }

  ChurchLedgerEntry copyWith({
    String? id,
    String? churchId,
    String? districtId,
    DateTime? date,
    LedgerTransactionType? type,
    LedgerCategory? category,
    String? customCategoryLabel,
    double? amount,
    String? note,
    String? submittedBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? editedBy,
  }) {
    return ChurchLedgerEntry(
      id: id ?? this.id,
      churchId: churchId ?? this.churchId,
      districtId: districtId ?? this.districtId,
      date: date ?? this.date,
      type: type ?? this.type,
      category: category ?? this.category,
      customCategoryLabel: customCategoryLabel ?? this.customCategoryLabel,
      amount: amount ?? this.amount,
      note: note ?? this.note,
      submittedBy: submittedBy ?? this.submittedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      editedBy: editedBy ?? this.editedBy,
    );
  }

  @override
  String toString() {
    return 'ChurchLedgerEntry(id: $id, churchId: $churchId, date: $date, '
        'type: ${type.name}, category: ${category.name}, amount: $amount)';
  }
}
