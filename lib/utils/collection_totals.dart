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
