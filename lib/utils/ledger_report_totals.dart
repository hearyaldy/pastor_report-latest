import '../models/church_ledger_entry_model.dart';

class LedgerTotals {
  final Map<LedgerCategory, double> categoryTotals;
  final double totalIncome;
  final double totalExpense;
  final double net;

  LedgerTotals({
    required this.categoryTotals,
    required this.totalIncome,
    required this.totalExpense,
    required this.net,
  });
}

/// Sums ledger entries by category and income/expense, using integer-cents
/// arithmetic to avoid float drift (matches collection_totals.dart's
/// convention for money sums elsewhere in this app).
LedgerTotals ledgerCategoryTotals(Iterable<ChurchLedgerEntry> entries) {
  final categoryCents = <LedgerCategory, int>{};
  int incomeCents = 0;
  int expenseCents = 0;

  for (final entry in entries) {
    final cents = (entry.amount * 100).round();
    categoryCents.update(
      entry.category,
      (existing) => existing + cents,
      ifAbsent: () => cents,
    );
    if (entry.type == LedgerTransactionType.credit) {
      incomeCents += cents;
    } else {
      expenseCents += cents;
    }
  }

  return LedgerTotals(
    categoryTotals: categoryCents.map((k, v) => MapEntry(k, v / 100)),
    totalIncome: incomeCents / 100,
    totalExpense: expenseCents / 100,
    net: (incomeCents - expenseCents) / 100,
  );
}

/// Running balance as of the last entry in [entries], which must already be
/// sorted by date ascending. [openingBalance] carries forward any balance
/// from before the first entry in the list (e.g. prior months/years).
double ledgerRunningBalance(
  Iterable<ChurchLedgerEntry> entriesSortedByDateAscending, {
  double openingBalance = 0.0,
}) {
  int cents = (openingBalance * 100).round();
  for (final entry in entriesSortedByDateAscending) {
    cents += (entry.signedAmount * 100).round();
  }
  return cents / 100;
}
