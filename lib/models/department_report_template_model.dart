// lib/models/department_report_template_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// The kinds of inputs a [TemplateField] can render as in the dynamic
/// report filler. Adding a department or a field only ever needs one of
/// these — a genuinely new type needs a code change.
enum FieldType { text, number, currency, checkbox, dropdown, repeatingGroup }

FieldType fieldTypeFromName(String? name) {
  return FieldType.values.firstWhere(
    (t) => t.name == name,
    orElse: () => FieldType.text,
  );
}

/// One input in a [TemplateStep]. `subFields` is only used when
/// [type] is [FieldType.repeatingGroup] — one level of nesting, simple
/// types only (no nested repeating groups).
class TemplateField {
  final String id;
  final String label;
  final FieldType type;
  final bool required;
  final String? helpText;
  final List<String>? options; // dropdown
  final String? prefix; // e.g. 'RM' for currency
  final int? repeatCount; // repeatingGroup
  final List<String>? repeatLabels; // repeatingGroup, e.g. ['Month 1', ...]
  final List<TemplateField>? subFields; // repeatingGroup

  TemplateField({
    required this.id,
    required this.label,
    required this.type,
    this.required = true,
    this.helpText,
    this.options,
    this.prefix,
    this.repeatCount,
    this.repeatLabels,
    this.subFields,
  });

  factory TemplateField.fromMap(Map<String, dynamic> map) {
    return TemplateField(
      id: map['id'] ?? '',
      label: map['label'] ?? '',
      type: fieldTypeFromName(map['type']),
      required: map['required'] ?? true,
      helpText: map['helpText'],
      options: (map['options'] as List<dynamic>?)?.map((e) => '$e').toList(),
      prefix: map['prefix'],
      repeatCount: (map['repeatCount'] as num?)?.toInt(),
      repeatLabels:
          (map['repeatLabels'] as List<dynamic>?)?.map((e) => '$e').toList(),
      subFields: (map['subFields'] as List<dynamic>?)
          ?.map((f) => TemplateField.fromMap(Map<String, dynamic>.from(f as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'label': label,
      'type': type.name,
      'required': required,
      if (helpText != null) 'helpText': helpText,
      if (options != null) 'options': options,
      if (prefix != null) 'prefix': prefix,
      if (repeatCount != null) 'repeatCount': repeatCount,
      if (repeatLabels != null) 'repeatLabels': repeatLabels,
      if (subFields != null) 'subFields': subFields!.map((f) => f.toMap()).toList(),
    };
  }
}

/// One screen/page of the filler — a title plus the fields shown on it.
class TemplateStep {
  final String id;
  final String title;
  final String? subtitle;
  final List<TemplateField> fields;

  TemplateStep({
    required this.id,
    required this.title,
    this.subtitle,
    this.fields = const [],
  });

  factory TemplateStep.fromMap(Map<String, dynamic> map) {
    return TemplateStep(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      subtitle: map['subtitle'],
      fields: (map['fields'] as List<dynamic>?)
              ?.map((f) => TemplateField.fromMap(Map<String, dynamic>.from(f as Map)))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      if (subtitle != null) 'subtitle': subtitle,
      'fields': fields.map((f) => f.toMap()).toList(),
    };
  }
}

/// An admin-authored quarterly department report definition. District
/// Pastors fill one of these in per church/quarter via the generic
/// dynamic filler; no code change is needed to add a department or field.
class DepartmentReportTemplate {
  final String id;
  final String key; // slug, e.g. 'kanak_kanak' — used in submission doc IDs
  final String name;
  final String? description;
  final bool isActive;
  final int order;
  final List<TemplateStep> steps;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;
  // null = the shared/default template (Admin/Super Admin authored, every
  // mission uses it). Set = one mission's own Premium-gated customization of
  // that department's form — see DepartmentReportTemplateProvider's
  // activeTemplatesForMission, which prefers this over the same-key default.
  final String? missionId;

  DepartmentReportTemplate({
    required this.id,
    required this.key,
    required this.name,
    this.description,
    this.isActive = true,
    this.order = 0,
    this.steps = const [],
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.missionId,
  });

  factory DepartmentReportTemplate.fromMap(Map<String, dynamic> map, String id) {
    return DepartmentReportTemplate(
      id: id,
      key: map['key'] ?? '',
      name: map['name'] ?? '',
      description: map['description'],
      isActive: map['isActive'] ?? true,
      order: (map['order'] as num?)?.toInt() ?? 0,
      steps: (map['steps'] as List<dynamic>?)
              ?.map((s) => TemplateStep.fromMap(Map<String, dynamic>.from(s as Map)))
              .toList() ??
          [],
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
      createdBy: map['createdBy'],
      missionId: map['missionId'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'key': key,
      'name': name,
      if (description != null) 'description': description,
      'isActive': isActive,
      'order': order,
      'steps': steps.map((s) => s.toMap()).toList(),
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (createdBy != null) 'createdBy': createdBy,
      if (missionId != null) 'missionId': missionId,
    };
  }

  /// Every field across every step, flattened — used for validation and
  /// generic aggregation without caring which step a field lives on.
  List<TemplateField> get allFields => steps.expand((s) => s.fields).toList();

  DepartmentReportTemplate copyWith({
    String? name,
    String? description,
    bool? isActive,
    int? order,
    List<TemplateStep>? steps,
  }) {
    return DepartmentReportTemplate(
      id: id,
      key: key,
      name: name ?? this.name,
      description: description ?? this.description,
      isActive: isActive ?? this.isActive,
      order: order ?? this.order,
      steps: steps ?? this.steps,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      createdBy: createdBy,
      missionId: missionId,
    );
  }
}
