import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:pastor_report/models/church_ledger_entry_model.dart';
import 'package:pastor_report/services/ledger_financial_report_sync.dart';
import 'package:pastor_report/utils/ledger_report_totals.dart';

/// Firestore-backed CRUD and queries for church treasurer ledger entries.
///
/// Deliberately has no mission-level read or aggregate method anywhere in
/// this file — [getLedgerAggregateByDistrict]/[getLedgerEntriesByDistrict]
/// are the only cross-church reads, and both take a districtId, never a
/// missionId. Ledger detail must never be aggregable at mission level; a
/// future change adding a mission-level method here is a requirement
/// violation and should be rejected in review.
class ChurchLedgerService {
  static final ChurchLedgerService instance = ChurchLedgerService._internal();
  factory ChurchLedgerService() => instance;
  ChurchLedgerService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collectionName = 'church_ledger_entries';

  /// Creates the entry, then syncs the month's FinancialReport total.
  /// Throws [LedgerMonthFinalizedException] if the entry's month is locked.
  Future<String> createEntry(ChurchLedgerEntry entry) async {
    try {
      final docRef = _firestore.collection(_collectionName).doc();
      final entryWithId = entry.copyWith(id: docRef.id);
      await docRef.set(entryWithId.toMap());
      await syncMonthlyFinancialReportFromLedger(
        churchId: entry.churchId,
        month: entry.date,
      );
      return docRef.id;
    } catch (e) {
      debugPrint('❌ Failed to create ledger entry: $e');
      rethrow;
    }
  }

  /// Updates the entry, then syncs the month's FinancialReport total.
  /// Throws [LedgerMonthFinalizedException] if the entry's month is locked.
  Future<void> updateEntry(ChurchLedgerEntry entry) async {
    try {
      final updated = entry.copyWith(updatedAt: DateTime.now());
      await _firestore
          .collection(_collectionName)
          .doc(entry.id)
          .update(updated.toMap());
      await syncMonthlyFinancialReportFromLedger(
        churchId: entry.churchId,
        month: entry.date,
      );
    } catch (e) {
      debugPrint('❌ Failed to update ledger entry: $e');
      rethrow;
    }
  }

  /// Deletes the entry, then syncs the month's FinancialReport total.
  Future<void> deleteEntry(String entryId) async {
    try {
      final entry = await getEntryById(entryId);
      await _firestore.collection(_collectionName).doc(entryId).delete();
      if (entry != null) {
        await syncMonthlyFinancialReportFromLedger(
          churchId: entry.churchId,
          month: entry.date,
        );
      }
    } catch (e) {
      throw Exception('Failed to delete ledger entry: $e');
    }
  }

  Future<ChurchLedgerEntry?> getEntryById(String entryId) async {
    final doc = await _firestore.collection(_collectionName).doc(entryId).get();
    if (!doc.exists) return null;
    return ChurchLedgerEntry.fromSnapshot(doc);
  }

  /// Church-scoped entries. Pass [month] for a single calendar month, or
  /// [startDate]/[endDate] for an arbitrary range (quarter/year reports,
  /// running balance).
  Future<List<ChurchLedgerEntry>> getLedgerEntriesByChurch(
    String churchId, {
    DateTime? month,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      Query query =
          _firestore.collection(_collectionName).where('churchId', isEqualTo: churchId);

      final range = _resolveRange(month: month, startDate: startDate, endDate: endDate);
      if (range != null) {
        query = query
            .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(range.start))
            .where('date', isLessThanOrEqualTo: Timestamp.fromDate(range.end));
      }

      final snapshot = await query.orderBy('date').get();
      return snapshot.docs
          .map((doc) => ChurchLedgerEntry.fromSnapshot(doc))
          .toList();
    } catch (e) {
      throw Exception('Failed to get ledger entries for church: $e');
    }
  }

  Stream<List<ChurchLedgerEntry>> streamLedgerEntriesByChurch(
    String churchId, {
    DateTime? month,
  }) {
    Query query =
        _firestore.collection(_collectionName).where('churchId', isEqualTo: churchId);

    final range = _resolveRange(month: month);
    if (range != null) {
      query = query
          .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(range.start))
          .where('date', isLessThanOrEqualTo: Timestamp.fromDate(range.end));
    }

    return query.orderBy('date').snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => ChurchLedgerEntry.fromSnapshot(doc))
              .toList(),
        );
  }

  /// All entries for [churchId] up to and including [asOfDate], ordered by
  /// date ascending — walk the result and accumulate `signedAmount` to get
  /// a running balance (see `ledgerRunningBalance` in ledger_report_totals.dart).
  Future<List<ChurchLedgerEntry>> getLedgerEntriesForRunningBalance(
    String churchId, {
    required DateTime asOfDate,
  }) async {
    try {
      final endOfDay = DateTime(asOfDate.year, asOfDate.month, asOfDate.day, 23, 59, 59);
      final snapshot = await _firestore
          .collection(_collectionName)
          .where('churchId', isEqualTo: churchId)
          .where('date', isLessThanOrEqualTo: Timestamp.fromDate(endOfDay))
          .orderBy('date')
          .get();
      return snapshot.docs
          .map((doc) => ChurchLedgerEntry.fromSnapshot(doc))
          .toList();
    } catch (e) {
      throw Exception('Failed to get ledger running balance entries: $e');
    }
  }

  /// District-scoped aggregate (category sums) for a single month. The
  /// only cross-church read in this service — used exclusively by the
  /// district pastor summary. Every entry is denormalized with districtId
  /// at write time, so this is a plain field-equality + date-range query,
  /// with no legacy/untagged-data fan-in needed.
  Future<Map<String, double>> getLedgerAggregateByDistrict(
    String districtId,
    DateTime month,
  ) async {
    final entries = await getLedgerEntriesByDistrict(districtId, month);
    final totals = ledgerCategoryTotals(entries);
    return {
      'totalIncome': totals.totalIncome,
      'totalExpense': totals.totalExpense,
      'net': totals.net,
      ...totals.categoryTotals.map((k, v) => MapEntry(k.name, v)),
    };
  }

  Future<List<ChurchLedgerEntry>> getLedgerEntriesByDistrict(
    String districtId,
    DateTime month,
  ) async {
    try {
      final range = _resolveRange(month: month)!;
      final snapshot = await _firestore
          .collection(_collectionName)
          .where('districtId', isEqualTo: districtId)
          .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(range.start))
          .where('date', isLessThanOrEqualTo: Timestamp.fromDate(range.end))
          .get();
      return snapshot.docs
          .map((doc) => ChurchLedgerEntry.fromSnapshot(doc))
          .toList();
    } catch (e) {
      throw Exception('Failed to aggregate district ledger data: $e');
    }
  }

  _DateRange? _resolveRange({DateTime? month, DateTime? startDate, DateTime? endDate}) {
    if (month != null) {
      final start = DateTime(month.year, month.month, 1);
      final end = DateTime(month.year, month.month + 1, 0, 23, 59, 59);
      return _DateRange(start, end);
    }
    if (startDate != null && endDate != null) {
      return _DateRange(startDate, endDate);
    }
    return null;
  }
}

class _DateRange {
  final DateTime start;
  final DateTime end;
  _DateRange(this.start, this.end);
}
