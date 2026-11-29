import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/models/financial_report_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/district_model.dart';
import 'package:pastor_report/utils/collection_totals.dart';

FinancialReport report(
  String id, {
  String status = 'submitted',
  String churchId = 'c',
  String? districtId = 'd',
  double tithe = 100,
  DateTime? updatedAt,
}) => FinancialReport(
  id: id,
  churchId: churchId,
  districtId: districtId,
  missionId: 'm',
  month: DateTime(2026, 11),
  year: 2026,
  tithe: tithe,
  offerings: 20,
  specialOfferings: 5,
  customFinanceTypes: [
    {'label': 'Custom', 'amount': 3},
  ],
  submittedBy: 'p',
  submittedAt: DateTime(2026, 11),
  createdAt: DateTime(2026, 11),
  updatedAt: updatedAt,
  status: status,
);
void main() {
  test(
    'collection totals include custom entries, use cents and prefer approval before recency',
    () {
      final records = [
        report('approved', status: 'approved'),
        report(
          'draft',
          status: 'draft',
          tithe: 999,
          updatedAt: DateTime(2026, 11, 29),
        ),
      ];
      expect(selectCollectionReports(records).single.id, 'approved');
      expect(collectionTotals(records), {
        'tithe': 100.0,
        'offerings': 20.0,
        'specialOfferings': 5.0,
        'custom': 3.0,
        'total': 128.0,
      });
    },
  );
  test(
    'conflicting assignment is excluded once before scope projection and missing district can be inferred',
    () {
      final church = Church(
        id: 'c',
        userId: 'p',
        churchName: 'Church',
        elderName: 'Elder',
        status: ChurchStatus.organizedChurch,
        elderEmail: '',
        elderPhone: '',
        createdAt: DateTime(2026),
        districtId: 'd',
        missionId: 'm',
      );
      final district = District(
        id: 'd',
        name: 'District',
        code: 'D',
        regionId: 'r',
        missionId: 'm',
        createdAt: DateTime(2026),
        createdBy: 'p',
      );
      final selection = prepareCollectionReports(
        [
          report('old'),
          report('new', districtId: 'wrong', updatedAt: DateTime(2026, 11, 29)),
        ],
        [church],
        [district],
        ['m'],
      );
      expect(selection.reports, isEmpty);
      expect(selection.issues.length, 1);
      final inferred = prepareCollectionReports(
        [report('legacy', districtId: null)],
        [church],
        [district],
        ['m'],
      );
      expect(inferred.reports.single.districtId, 'd');
    },
  );
  test(
    'monthly and district percentages use the larger amount and same tolerance',
    () {
      expect(collectionDifferencePercent(110, 100).toStringAsFixed(2), '9.09');
      expect(collectionDifferencePercent(100, 0), 100);
      expect(collectionAmountsMatch(100.5, 100), true);
      expect(collectionAmountsMatch(1.02, 1), false);
    },
  );
}
