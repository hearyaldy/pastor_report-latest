import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';

class QuarterlyDepartmentReportService {
  static final QuarterlyDepartmentReportService instance =
      QuarterlyDepartmentReportService._internal();
  factory QuarterlyDepartmentReportService() => instance;
  QuarterlyDepartmentReportService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collectionName = 'quarterly_department_reports';

  /// Create or overwrite a report. Deterministic doc IDs mean a re-submission
  /// for the same church/year/quarter/department simply edits the existing doc.
  Future<void> saveReport(QuarterlyDepartmentReport report) async {
    try {
      await _firestore
          .collection(_collectionName)
          .doc(report.id)
          .set(report.toMap());
    } catch (e) {
      throw Exception('Failed to save quarterly department report: $e');
    }
  }

  Future<QuarterlyDepartmentReport?> getReport(
    String churchId,
    int year,
    int quarter,
    String departmentKey,
  ) async {
    try {
      final id = QuarterlyDepartmentReport.buildId(
        churchId: churchId,
        year: year,
        quarter: quarter,
        departmentKey: departmentKey,
      );
      final doc = await _firestore.collection(_collectionName).doc(id).get();
      if (doc.exists) {
        return QuarterlyDepartmentReport.fromSnapshot(doc);
      }
      return null;
    } catch (e) {
      throw Exception('Failed to get quarterly department report: $e');
    }
  }

  /// Stream all reports for a district for a given year/quarter (real-time).
  Stream<List<QuarterlyDepartmentReport>> streamReportsByDistrict(
    String districtId,
    int year,
    int quarter,
  ) {
    return _firestore
        .collection(_collectionName)
        .where('districtId', isEqualTo: districtId)
        .where('year', isEqualTo: year)
        .where('quarter', isEqualTo: quarter)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => QuarterlyDepartmentReport.fromSnapshot(doc))
            .toList());
  }

  /// Stream all reports for a mission for a given year/quarter (real-time) —
  /// used by the mission-scope consolidated summary.
  Stream<List<QuarterlyDepartmentReport>> streamReportsByMission(
    String missionId,
    int year,
    int quarter,
  ) {
    return _firestore
        .collection(_collectionName)
        .where('missionId', isEqualTo: missionId)
        .where('year', isEqualTo: year)
        .where('quarter', isEqualTo: quarter)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => QuarterlyDepartmentReport.fromSnapshot(doc))
            .toList());
  }

  /// Stream all reports for a single church (real-time).
  Stream<List<QuarterlyDepartmentReport>> streamReportsByChurch(
      String churchId) {
    return _firestore
        .collection(_collectionName)
        .where('churchId', isEqualTo: churchId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => QuarterlyDepartmentReport.fromSnapshot(doc))
            .toList());
  }
}
