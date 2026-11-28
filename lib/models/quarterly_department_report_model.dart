import 'package:cloud_firestore/cloud_firestore.dart';

/// A District Pastor's quarterly department report for one church, filled
/// against a [DepartmentReportTemplate] (see department_report_template_model.dart).
///
/// `values` maps a [TemplateField.id] to:
/// - a scalar (String/num/bool) for text/number/currency/checkbox/dropdown
/// - a `List<Map<String, dynamic>>` (one map per repeat iteration, keyed by
///   sub-field id) for a `repeatingGroup` field
class QuarterlyDepartmentReport {
  final String id; // {churchId}_{year}_Q{quarter}_{departmentKey}
  final String churchId;
  final String churchName;
  final String districtId;
  final String? missionId;
  final int year;
  final int quarter; // 1-4
  final String templateId;
  final String departmentKey;
  final String departmentName;
  final String submittedBy;
  final String submittedByName;
  final DateTime submittedAt;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? editedBy;
  final Map<String, dynamic> values;

  QuarterlyDepartmentReport({
    required this.id,
    required this.churchId,
    required this.churchName,
    required this.districtId,
    this.missionId,
    required this.year,
    required this.quarter,
    required this.templateId,
    required this.departmentKey,
    required this.departmentName,
    required this.submittedBy,
    required this.submittedByName,
    required this.submittedAt,
    required this.createdAt,
    this.updatedAt,
    this.editedBy,
    this.values = const {},
  });

  /// Builds the deterministic doc ID for a church+quarter+department.
  static String buildId({
    required String churchId,
    required int year,
    required int quarter,
    required String departmentKey,
  }) {
    return '${churchId}_${year}_Q${quarter}_$departmentKey';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'churchId': churchId,
      'churchName': churchName,
      'districtId': districtId,
      'missionId': missionId,
      'year': year,
      'quarter': quarter,
      'templateId': templateId,
      'departmentKey': departmentKey,
      'departmentName': departmentName,
      'submittedBy': submittedBy,
      'submittedByName': submittedByName,
      'submittedAt': Timestamp.fromDate(submittedAt),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': updatedAt != null ? Timestamp.fromDate(updatedAt!) : null,
      'editedBy': editedBy,
      'values': values,
    };
  }

  factory QuarterlyDepartmentReport.fromMap(Map<String, dynamic> map) {
    return QuarterlyDepartmentReport(
      id: map['id'] ?? '',
      churchId: map['churchId'] ?? '',
      churchName: map['churchName'] ?? '',
      districtId: map['districtId'] ?? '',
      missionId: map['missionId'],
      year: (map['year'] as num?)?.toInt() ?? DateTime.now().year,
      quarter: (map['quarter'] as num?)?.toInt() ?? 1,
      templateId: map['templateId'] ?? '',
      departmentKey: map['departmentKey'] ?? '',
      departmentName: map['departmentName'] ?? '',
      submittedBy: map['submittedBy'] ?? '',
      submittedByName: map['submittedByName'] ?? '',
      submittedAt: (map['submittedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
      editedBy: map['editedBy'],
      values: map['values'] != null
          ? Map<String, dynamic>.from(map['values'] as Map)
          : {},
    );
  }

  factory QuarterlyDepartmentReport.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return QuarterlyDepartmentReport.fromMap(data);
  }

  QuarterlyDepartmentReport copyWith({
    String? id,
    String? churchId,
    String? churchName,
    String? districtId,
    String? missionId,
    int? year,
    int? quarter,
    String? templateId,
    String? departmentKey,
    String? departmentName,
    String? submittedBy,
    String? submittedByName,
    DateTime? submittedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? editedBy,
    Map<String, dynamic>? values,
  }) {
    return QuarterlyDepartmentReport(
      id: id ?? this.id,
      churchId: churchId ?? this.churchId,
      churchName: churchName ?? this.churchName,
      districtId: districtId ?? this.districtId,
      missionId: missionId ?? this.missionId,
      year: year ?? this.year,
      quarter: quarter ?? this.quarter,
      templateId: templateId ?? this.templateId,
      departmentKey: departmentKey ?? this.departmentKey,
      departmentName: departmentName ?? this.departmentName,
      submittedBy: submittedBy ?? this.submittedBy,
      submittedByName: submittedByName ?? this.submittedByName,
      submittedAt: submittedAt ?? this.submittedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      editedBy: editedBy ?? this.editedBy,
      values: values ?? this.values,
    );
  }

  @override
  String toString() {
    return 'QuarterlyDepartmentReport(id: $id, churchId: $churchId, year: $year, quarter: $quarter, departmentKey: $departmentKey)';
  }
}
