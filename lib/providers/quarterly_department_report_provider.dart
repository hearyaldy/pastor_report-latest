import 'dart:async';
import 'package:flutter/material.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';
import 'package:pastor_report/services/quarterly_department_report_service.dart';

enum ReportSubmissionStatus { submitted, pending }

class QuarterlyDepartmentReportProvider with ChangeNotifier {
  final QuarterlyDepartmentReportService _service =
      QuarterlyDepartmentReportService();

  int _selectedYear = DateTime.now().year;
  int _selectedQuarter = ((DateTime.now().month - 1) ~/ 3) + 1;
  List<QuarterlyDepartmentReport> _districtReports = [];
  bool _isLoading = false;
  StreamSubscription<List<QuarterlyDepartmentReport>>? _districtSubscription;

  int get selectedYear => _selectedYear;
  int get selectedQuarter => _selectedQuarter;
  List<QuarterlyDepartmentReport> get districtReports => _districtReports;
  bool get isLoading => _isLoading;

  /// Subscribes to real-time reports for a district/year/quarter. Safe to
  /// call again with new params (e.g. when the user changes the quarter
  /// selector) — replaces the previous subscription.
  void loadDistrictReports(String districtId, int year, int quarter) {
    _selectedYear = year;
    _selectedQuarter = quarter;
    _isLoading = true;
    notifyListeners();

    _districtSubscription?.cancel();
    _districtSubscription = _service
        .streamReportsByDistrict(districtId, year, quarter)
        .listen((reports) {
      _districtReports = reports;
      _isLoading = false;
      notifyListeners();
    });
  }

  /// Derived, in-memory lookup — no extra Firestore reads.
  ReportSubmissionStatus statusFor(String churchId, String departmentKey) {
    final exists = _districtReports.any(
      (r) => r.churchId == churchId && r.departmentKey == departmentKey,
    );
    return exists ? ReportSubmissionStatus.submitted : ReportSubmissionStatus.pending;
  }

  QuarterlyDepartmentReport? reportFor(String churchId, String departmentKey) {
    try {
      return _districtReports.firstWhere(
        (r) => r.churchId == churchId && r.departmentKey == departmentKey,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> submitReport(QuarterlyDepartmentReport report) async {
    await _service.saveReport(report);
  }

  @override
  void dispose() {
    _districtSubscription?.cancel();
    super.dispose();
  }
}
