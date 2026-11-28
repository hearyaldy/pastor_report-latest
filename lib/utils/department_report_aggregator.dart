// lib/utils/department_report_aggregator.dart
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';

/// A field's aggregated figure across every submitted report in scope.
/// Exactly one of [total] (number/currency) or [tally] (dropdown value ->
/// count) or [trueCount] (checkbox) is set, depending on the field's type.
/// Text fields are intentionally left out — free text doesn't aggregate.
class FieldAggregate {
  final String fieldId;
  final String label;
  final FieldType type;
  final String? prefix;
  final num? total;
  final int? trueCount;
  final Map<String, int>? tally;
  final String? repeatLabel; // set when this came from inside a repeatingGroup

  FieldAggregate({
    required this.fieldId,
    required this.label,
    required this.type,
    this.prefix,
    this.total,
    this.trueCount,
    this.tally,
    this.repeatLabel,
  });
}

/// The full aggregate for one template over a set of submitted reports.
class TemplateAggregate {
  final int submittedCount;
  final int totalChurches;
  final List<FieldAggregate> fields;

  TemplateAggregate({
    required this.submittedCount,
    required this.totalChurches,
    required this.fields,
  });
}

/// Generic aggregation over any [DepartmentReportTemplate] — works for a
/// brand-new department with no extra code, since it only relies on the
/// field *type*, never a specific field id.
TemplateAggregate aggregateReports({
  required DepartmentReportTemplate template,
  required List<QuarterlyDepartmentReport> reports,
  required int totalChurches,
}) {
  final fieldAggregates = <FieldAggregate>[];

  for (final field in template.allFields) {
    if (field.type == FieldType.repeatingGroup) {
      final subFields = field.subFields ?? [];
      final repeatCount = field.repeatCount ?? 0;
      for (var i = 0; i < repeatCount; i++) {
        final repeatLabel = (field.repeatLabels != null && i < field.repeatLabels!.length)
            ? field.repeatLabels![i]
            : '${field.label} ${i + 1}';
        for (final sub in subFields) {
          fieldAggregates.add(_aggregateOne(
            fieldId: field.id,
            label: sub.label,
            type: sub.type,
            prefix: sub.prefix,
            repeatLabel: repeatLabel,
            values: reports.map((r) {
              final group = r.values[field.id];
              if (group is List && i < group.length) {
                final entry = group[i];
                if (entry is Map) return entry[sub.id];
              }
              return null;
            }),
          ));
        }
      }
    } else {
      fieldAggregates.add(_aggregateOne(
        fieldId: field.id,
        label: field.label,
        type: field.type,
        prefix: field.prefix,
        values: reports.map((r) => r.values[field.id]),
      ));
    }
  }

  return TemplateAggregate(
    submittedCount: reports.length,
    totalChurches: totalChurches,
    fields: fieldAggregates,
  );
}

FieldAggregate _aggregateOne({
  required String fieldId,
  required String label,
  required FieldType type,
  String? prefix,
  String? repeatLabel,
  required Iterable<dynamic> values,
}) {
  switch (type) {
    case FieldType.number:
    case FieldType.currency:
      num total = 0;
      for (final v in values) {
        if (v is num) total += v;
        if (v is String) total += num.tryParse(v) ?? 0;
      }
      return FieldAggregate(
          fieldId: fieldId,
          label: label,
          type: type,
          prefix: prefix,
          total: total,
          repeatLabel: repeatLabel);
    case FieldType.checkbox:
      final trueCount = values.where((v) => v == true).length;
      return FieldAggregate(
          fieldId: fieldId,
          label: label,
          type: type,
          trueCount: trueCount,
          repeatLabel: repeatLabel);
    case FieldType.dropdown:
      final tally = <String, int>{};
      for (final v in values) {
        if (v == null) continue;
        final key = '$v';
        tally[key] = (tally[key] ?? 0) + 1;
      }
      return FieldAggregate(
          fieldId: fieldId,
          label: label,
          type: type,
          tally: tally,
          repeatLabel: repeatLabel);
    case FieldType.text:
    case FieldType.repeatingGroup:
      // Free text isn't aggregated; nested repeatingGroups aren't supported
      // (TemplateField.subFields is restricted to simple types).
      return FieldAggregate(fieldId: fieldId, label: label, type: type, repeatLabel: repeatLabel);
  }
}
