// lib/utils/department_report_formatting.dart
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';

/// Formats one field's raw value for display — shared by the on-screen
/// per-church breakdown and the PDF export so they never disagree.
String formatFieldValue(TemplateField field, dynamic value) {
  if (value == null) return '-';
  switch (field.type) {
    case FieldType.currency:
      final n = value is num ? value : num.tryParse('$value');
      final prefix = field.prefix != null ? '${field.prefix} ' : '';
      return n != null ? '$prefix${n.toStringAsFixed(2)}' : '$value';
    case FieldType.checkbox:
      return value == true ? 'Yes' : 'No';
    default:
      return '$value';
  }
}

/// Flattens a list of fields' raw values (keyed by field id, as stored in
/// [QuarterlyDepartmentReport.values]) into label/value display rows —
/// including expanding a repeatingGroup into one row per sub-field per
/// repeat iteration. The shared primitive behind both
/// [displayRowsForReport] (whole template) and [displayRowsForStep] (one
/// step at a time, e.g. for PDF section breaks).
List<MapEntry<String, String>> displayRowsForFields(
  List<TemplateField> fields,
  Map<String, dynamic> values,
) {
  final rows = <MapEntry<String, String>>[];
  for (final field in fields) {
    final raw = values[field.id];
    if (field.type == FieldType.repeatingGroup) {
      final subFields = field.subFields ?? [];
      final list = raw is List ? raw : const [];
      for (var i = 0; i < list.length; i++) {
        final entry = list[i];
        final label = (field.repeatLabels != null && i < field.repeatLabels!.length)
            ? field.repeatLabels![i]
            : '${field.label} ${i + 1}';
        if (entry is Map) {
          for (final sub in subFields) {
            rows.add(MapEntry('$label — ${sub.label}', formatFieldValue(sub, entry[sub.id])));
          }
        }
      }
    } else {
      rows.add(MapEntry(field.label, formatFieldValue(field, raw)));
    }
  }
  return rows;
}

List<MapEntry<String, String>> displayRowsForReport(
  DepartmentReportTemplate template,
  QuarterlyDepartmentReport report,
) {
  return displayRowsForFields(template.allFields, report.values);
}

List<MapEntry<String, String>> displayRowsForStep(
  TemplateStep step,
  QuarterlyDepartmentReport report,
) {
  return displayRowsForFields(step.fields, report.values);
}
