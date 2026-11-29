import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:pastor_report/models/church_ledger_entry_model.dart';
import 'package:pastor_report/models/financial_report_model.dart';
import 'package:pastor_report/services/church_ledger_service.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/financial_report_service.dart';

/// Thrown when a ledger entry's month is already finalized (status
/// 'submitted' on the synced FinancialReport) and the caller should warn
/// the treasurer to unlock the month before adding/editing more entries.
class LedgerMonthFinalizedException implements Exception {
  final String message;
  LedgerMonthFinalizedException(this.message);
  @override
  String toString() => message;
}

/// Recomputes the church+month's tithe/offerings/specialOfferings (and
/// other income/expense categories, folded into customFinanceTypes) from
/// this month's ledger entries, and writes the result into the matching
/// FinancialReport doc — the same doc district/mission aggregates already
/// read via financial_report_service.dart, completely unchanged.
///
/// Call this after every ChurchLedgerService create/update/delete, for the
/// month of the entry that changed. A sync failure is logged, never
/// rethrown, except for [LedgerMonthFinalizedException] which the caller
/// should surface to the user (the save itself should still have gone
/// through if the UI already blocked edits to a locked month, so this is
/// a defense-in-depth check, not a primary gate).
Future<void> syncMonthlyFinancialReportFromLedger({
  required String churchId,
  required DateTime month,
}) async {
  debugPrint('🔄 LEDGER SYNC start: churchId=$churchId month=${month.toIso8601String()} '
      'actorUid=${FirebaseAuth.instance.currentUser?.uid}');
  try {
    // The security rule requires submittedBy (on create) and editedBy (on
    // every write) to equal request.auth.uid exactly — the signed-in caller
    // right now, not whichever entry happens to sort last in the month.
    final actorUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final reportService = FinancialReportService.instance;
    final existing = await reportService.getReportByChurchAndMonth(churchId, month);
    debugPrint('🔄 LEDGER SYNC existing report: '
        '${existing == null ? 'none (will create)' : 'id=${existing.id} status=${existing.status} tithe=${existing.tithe}'}');

    if (existing != null && existing.status == 'submitted') {
      throw LedgerMonthFinalizedException(
        'This month is finalized. Unlock it before adding more ledger entries.',
      );
    }

    final entries = await ChurchLedgerService.instance.getLedgerEntriesByChurch(
      churchId,
      month: month,
    );
    debugPrint('🔄 LEDGER SYNC entries found for month: ${entries.length}');

    double titheTotal = 0, offeringTotal = 0, specialOfferingTotal = 0;
    final customFinanceTypes = <Map<String, dynamic>>[];

    for (final entry in entries) {
      switch (entry.category) {
        case LedgerCategory.tithe:
          titheTotal += entry.amount;
          break;
        case LedgerCategory.offering:
          offeringTotal += entry.amount;
          break;
        case LedgerCategory.specialOffering:
          specialOfferingTotal += entry.amount;
          break;
        default:
          // Every other income/expense category (otherIncome, utilities,
          // salary, maintenance, otherExpense, custom) is bookkeeping detail
          // that must not inflate tithe/offerings — fold it into
          // customFinanceTypes so totalFinancial/collectionTotals still see
          // it, without it being mistaken for remittance income upstream.
          final label = entry.category == LedgerCategory.custom
              ? (entry.customCategoryLabel ?? 'Other')
              : entry.category.name;
          final signedAmount = entry.type == LedgerTransactionType.credit
              ? entry.amount
              : -entry.amount;
          customFinanceTypes.add({'name': label, 'amount': signedAmount});
      }
    }

    debugPrint('🔄 LEDGER SYNC totals: tithe=$titheTotal offerings=$offeringTotal '
        'specialOfferings=$specialOfferingTotal custom=${customFinanceTypes.length}');

    if (existing == null) {
      final church = await ChurchService.instance.getChurchById(churchId);
      debugPrint('🔄 LEDGER SYNC creating report for church=${church?.churchName} '
          'missionId=${church?.missionId} districtId=${church?.districtId}');
      await reportService.createReport(FinancialReport(
        id: '',
        churchId: churchId,
        districtId: church?.districtId,
        regionId: church?.regionId,
        missionId: church?.missionId,
        month: DateTime(month.year, month.month, 1),
        year: month.year,
        tithe: titheTotal,
        offerings: offeringTotal,
        specialOfferings: specialOfferingTotal,
        customFinanceTypes: customFinanceTypes,
        submittedBy: actorUid,
        submittedAt: DateTime.now(),
        createdAt: DateTime.now(),
        status: 'draft',
        editedBy: actorUid,
      ));
    } else {
      await reportService.updateReport(existing.copyWith(
        tithe: titheTotal,
        offerings: offeringTotal,
        specialOfferings: specialOfferingTotal,
        customFinanceTypes: customFinanceTypes,
        editedBy: actorUid,
      ));
    }
    debugPrint('✅ LEDGER SYNC succeeded for $churchId / ${month.toIso8601String()}');
  } on LedgerMonthFinalizedException {
    rethrow;
  } catch (e, st) {
    debugPrint('⚠️ Ledger→FinancialReport sync failed for $churchId / $month: $e');
    debugPrint('$st');
  }
}
