import '../models/borang_b_model.dart';
import '../models/church_model.dart';
import '../models/district_model.dart';
import '../models/financial_report_model.dart';

int collectionStatusRank(String status) =>
    status == 'approved' || status == 'verified'
    ? 2
    : status == 'submitted'
    ? 1
    : 0;

/// Choose before applying reporting scope: approved, submitted, then draft.
List<FinancialReport> selectCollectionReports(
  Iterable<FinancialReport> records,
) {
  final sorted = records.toList()
    ..sort((a, b) {
      final status = collectionStatusRank(
        b.status,
      ).compareTo(collectionStatusRank(a.status));
      if (status != 0) return status;
      final time = (b.updatedAt ?? b.createdAt).compareTo(
        a.updatedAt ?? a.createdAt,
      );
      return time != 0 ? time : a.id.compareTo(b.id);
    });
  final selected = <String, FinancialReport>{};
  for (final report in sorted) {
    final key =
        '${report.churchId.isEmpty ? report.id : report.churchId}:${report.month.year}:${report.month.month}';
    selected.putIfAbsent(key, () => report);
  }
  return selected.values.toList();
}

Map<String, double> collectionTotals(Iterable<FinancialReport> records) {
  int tithe = 0, offerings = 0, special = 0, custom = 0;
  for (final report in selectCollectionReports(records)) {
    tithe += (report.tithe * 100).round();
    offerings += (report.offerings * 100).round();
    special += (report.specialOfferings * 100).round();
    for (final entry in report.customFinanceTypes) {
      custom += (((entry['amount'] as num?)?.toDouble() ?? 0) * 100).round();
    }
  }
  return {
    'tithe': tithe / 100,
    'offerings': offerings / 100,
    'specialOfferings': special / 100,
    'custom': custom / 100,
    'total': (tithe + offerings + special + custom) / 100,
  };
}

double collectionDifferencePercent(double a, double b) {
  final left = (a * 100).round(), right = (b * 100).round();
  final larger = left > right ? left : right;
  return larger > 0 ? (left - right).abs() / larger * 100 : 0;
}

bool collectionAmountsMatch(double a, double b) {
  final larger = a > b ? a : b;
  return larger >= 10
      ? collectionDifferencePercent(a, b) <= 1
      : ((a - b) * 100).round().abs() <= 1;
}

class CollectionSelection {
  final List<FinancialReport> reports;
  final List<String> issues;
  CollectionSelection(this.reports, this.issues);
}

CollectionSelection prepareCollectionReports(
  Iterable<FinancialReport> records,
  List<Church> churches,
  List<District> districts,
  List<String> missionAliases,
) {
  bool matches(String? value, Iterable<String> aliases) =>
      value != null &&
      aliases.any(
        (alias) => alias.trim().toLowerCase() == value.trim().toLowerCase(),
      );
  final selected = <FinancialReport>[];
  final issues = <String>[];
  for (final report in selectCollectionReports(records)) {
    final churchMatches = churches.where(
      (church) => church.id == report.churchId,
    );
    if (report.missionId?.isNotEmpty == true &&
        !matches(report.missionId, missionAliases) &&
        churchMatches.isEmpty) {
      continue;
    }
    if (churchMatches.isEmpty) {
      issues.add('${report.id}: church assignment unavailable');
      continue;
    }
    final church = churchMatches.first;
    final districtMatches = districts.where(
      (district) => matches(church.districtId, [
        district.id,
        district.name,
        district.code,
      ]),
    );
    if (districtMatches.isEmpty) {
      issues.add('${report.id}: church district unavailable');
      continue;
    }
    final district = districtMatches.first;
    if (!matches(
          church.missionId?.isNotEmpty == true
              ? church.missionId
              : district.missionId,
          missionAliases,
        ) ||
        !matches(district.missionId, missionAliases) ||
        (report.missionId?.isNotEmpty == true &&
            !matches(report.missionId, missionAliases)) ||
        (report.districtId?.isNotEmpty == true &&
            !matches(report.districtId, [
              district.id,
              district.name,
              district.code,
            ]))) {
      issues.add('${report.id}: report and church assignments conflict');
      continue;
    }
    selected.add(
      report.copyWith(districtId: district.id, missionId: missionAliases.first),
    );
  }
  return CollectionSelection(selected, issues);
}

/// One district's reconciliation between church Treasurer reports and that
/// district's Borang B report for the same month. Mirrors the web app's
/// `districtDiscrepancies` (src/lib/missionReporting.ts) so both apps agree
/// on what counts as a match or a discrepancy.
class DistrictDiscrepancy {
  final District district;
  final List<Church> churchesInDistrict;
  final List<Church> reportedChurches;
  final List<Church> missingChurches;
  final bool hasTreasurer;
  final bool hasBorangB;
  final double treasurerTithe;
  final double treasurerOfferings;
  final double treasurerTotal;
  final double borangBTithe;
  final double borangBOfferings;
  final double borangBTotal;
  final double difference;
  final double titheDifference;
  final double offeringsDifference;
  final double discrepancyPercent;
  final String status; // match | discrepancy | field_mismatch | missing_borangb | missing_treasurer

  DistrictDiscrepancy({
    required this.district,
    required this.churchesInDistrict,
    required this.reportedChurches,
    required this.missingChurches,
    required this.hasTreasurer,
    required this.hasBorangB,
    required this.treasurerTithe,
    required this.treasurerOfferings,
    required this.treasurerTotal,
    required this.borangBTithe,
    required this.borangBOfferings,
    required this.borangBTotal,
    required this.difference,
    required this.titheDifference,
    required this.offeringsDifference,
    required this.discrepancyPercent,
    required this.status,
  });

  int get totalChurchesInDistrict => churchesInDistrict.length;
  int get churchesWithTreasurerReports => reportedChurches.length;
  int get missingTreasurerReports => missingChurches.length;
  bool get hasMissingReports => missingTreasurerReports > 0;
  bool get hasDiscrepancy => status != 'match';
}

const Map<String, int> discrepancyStatusPriority = {
  'discrepancy': 4,
  'field_mismatch': 3,
  'missing_borangb': 2,
  'missing_treasurer': 1,
  'match': 0,
};

/// Sums each district's church-level Treasurer reports and compares them
/// against that district's Borang B report. Districts with neither report
/// are omitted. Only tithe + offerings are compared — Borang B has no
/// special/custom offerings fields, so those aren't like-for-like.
///
/// [financialReports] should already be deduplicated (e.g. via
/// [prepareCollectionReports]) and filtered to the period being compared.
List<DistrictDiscrepancy> districtDiscrepancies(
  List<District> districts,
  List<Church> churches,
  Iterable<FinancialReport> financialReports,
  Iterable<BorangBData> borangBReports,
) {
  final results = districts
      .map((district) {
        final districtChurches =
            churches.where((c) => c.districtId == district.id).toList();
        final churchIds = districtChurches.map((c) => c.id).toSet();

        final reports =
            financialReports.where((r) => churchIds.contains(r.churchId)).toList();
        final borangReports =
            borangBReports.where((r) => r.districtId == district.id).toList();

        double treasurerTithe = 0, treasurerOfferings = 0;
        final reportedIds = <String>{};
        for (final r in reports) {
          treasurerTithe += r.tithe;
          treasurerOfferings += r.offerings;
          if (r.churchId.isNotEmpty) reportedIds.add(r.churchId);
        }
        final treasurerTotal = treasurerTithe + treasurerOfferings;

        double borangTithe = 0, borangOfferings = 0;
        for (final r in borangReports) {
          borangTithe += r.tithe;
          borangOfferings += r.offerings;
        }
        final borangTotal = borangTithe + borangOfferings;

        final titheDifference =
            ((treasurerTithe - borangTithe) * 100).round().abs() / 100;
        final offeringsDifference =
            ((treasurerOfferings - borangOfferings) * 100).round().abs() / 100;
        final difference =
            ((treasurerTotal - borangTotal) * 100).round().abs() / 100;
        final discrepancyPercent =
            collectionDifferencePercent(treasurerTotal, borangTotal);

        final hasTreasurer = reports.isNotEmpty;
        final hasBorangB = borangReports.isNotEmpty;
        final String status;
        if (!hasTreasurer && !hasBorangB) {
          status = 'missing_both';
        } else if (!hasTreasurer) {
          status = 'missing_treasurer';
        } else if (!hasBorangB) {
          status = 'missing_borangb';
        } else if (difference <= 0.01 &&
            (titheDifference > 0.01 || offeringsDifference > 0.01)) {
          status = 'field_mismatch';
        } else if (!collectionAmountsMatch(treasurerTotal, borangTotal)) {
          status = 'discrepancy';
        } else {
          status = 'match';
        }

        return DistrictDiscrepancy(
          district: district,
          churchesInDistrict: districtChurches,
          reportedChurches: districtChurches
              .where((c) => reportedIds.contains(c.id))
              .toList(),
          missingChurches: districtChurches
              .where((c) => !reportedIds.contains(c.id))
              .toList(),
          hasTreasurer: hasTreasurer,
          hasBorangB: hasBorangB,
          treasurerTithe: treasurerTithe,
          treasurerOfferings: treasurerOfferings,
          treasurerTotal: treasurerTotal,
          borangBTithe: borangTithe,
          borangBOfferings: borangOfferings,
          borangBTotal: borangTotal,
          difference: difference,
          titheDifference: titheDifference,
          offeringsDifference: offeringsDifference,
          discrepancyPercent: discrepancyPercent,
          status: status,
        );
      })
      // Districts with neither report carry no reconciliation signal.
      .where((d) => d.hasTreasurer || d.hasBorangB)
      .toList();

  results.sort((a, b) {
    final priority = (discrepancyStatusPriority[b.status] ?? 0)
        .compareTo(discrepancyStatusPriority[a.status] ?? 0);
    return priority != 0 ? priority : b.difference.compareTo(a.difference);
  });
  return results;
}
