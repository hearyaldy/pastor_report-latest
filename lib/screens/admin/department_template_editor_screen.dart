// lib/screens/admin/department_template_editor_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/providers/department_report_template_provider.dart';

const _simpleFieldTypes = [
  FieldType.text,
  FieldType.number,
  FieldType.currency,
  FieldType.checkbox,
  FieldType.dropdown,
];

String fieldTypeLabel(FieldType type) {
  switch (type) {
    case FieldType.text:
      return 'Text';
    case FieldType.number:
      return 'Number';
    case FieldType.currency:
      return 'Currency';
    case FieldType.checkbox:
      return 'Yes/No';
    case FieldType.dropdown:
      return 'Dropdown';
    case FieldType.repeatingGroup:
      return 'Repeating group';
  }
}

/// Edits one [DepartmentReportTemplate]'s steps and fields. Saves are
/// immediate (each change calls `updateTemplate`) — District Pastors and
/// the summary screen see the live Firestore version next time they open
/// the screen, no rebuild needed.
class DepartmentTemplateEditorScreen extends StatefulWidget {
  final DepartmentReportTemplate template;
  const DepartmentTemplateEditorScreen({super.key, required this.template});

  @override
  State<DepartmentTemplateEditorScreen> createState() =>
      _DepartmentTemplateEditorScreenState();
}

class _DepartmentTemplateEditorScreenState
    extends State<DepartmentTemplateEditorScreen> {
  static const _uuid = Uuid();
  late DepartmentReportTemplate _template;

  @override
  void initState() {
    super.initState();
    _template = widget.template;
  }

  Future<void> _persist(DepartmentReportTemplate updated) async {
    setState(() => _template = updated);
    await context.read<DepartmentReportTemplateProvider>().updateTemplate(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_template.name),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Text('Active', style: TextStyle(fontSize: 13)),
                Switch(
                  value: _template.isActive,
                  onChanged: (v) => _persist(_template.copyWith(isActive: v)),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        itemCount: _template.steps.length,
        onReorder: (oldIndex, newIndex) {
          final steps = List<TemplateStep>.from(_template.steps);
          if (newIndex > oldIndex) newIndex--;
          final step = steps.removeAt(oldIndex);
          steps.insert(newIndex, step);
          _persist(_template.copyWith(steps: steps));
        },
        itemBuilder: (context, index) => _buildStepCard(_template.steps[index], index),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addStep,
        icon: const Icon(Icons.add),
        label: const Text('Add Step'),
      ),
    );
  }

  Widget _buildStepCard(TemplateStep step, int index) {
    return Card(
      key: ValueKey(step.id),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.drag_handle),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(step.title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                IconButton(icon: const Icon(Icons.edit, size: 20), onPressed: () => _editStep(step)),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => _deleteStep(step),
                ),
              ],
            ),
            const Divider(),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: step.fields.length,
              onReorder: (oldIndex, newIndex) {
                final fields = List<TemplateField>.from(step.fields);
                if (newIndex > oldIndex) newIndex--;
                final field = fields.removeAt(oldIndex);
                fields.insert(newIndex, field);
                _replaceStep(step.id, step.copyWithFields(fields));
              },
              itemBuilder: (context, i) => _buildFieldRow(step, step.fields[i]),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _showFieldEditor(step),
                icon: const Icon(Icons.add),
                label: const Text('Add Field'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldRow(TemplateStep step, TemplateField field) {
    return ListTile(
      key: ValueKey(field.id),
      dense: true,
      leading: const Icon(Icons.drag_indicator),
      title: Text(field.label),
      subtitle: Text(
        fieldTypeLabel(field.type) +
            (field.type == FieldType.repeatingGroup
                ? ' · ${field.repeatCount ?? 0}x${(field.subFields ?? []).length} fields'
                : '') +
            (field.required ? ' · Required' : ''),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.edit, size: 20),
            onPressed: () => _showFieldEditor(step, existing: field),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () => _deleteField(step, field),
          ),
        ],
      ),
    );
  }

  void _replaceStep(String stepId, TemplateStep updatedStep) {
    final steps = _template.steps.map((s) => s.id == stepId ? updatedStep : s).toList();
    _persist(_template.copyWith(steps: steps));
  }

  Future<void> _addStep() async {
    final titleController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Step'),
        content: TextField(
          controller: titleController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Step title'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('ADD')),
        ],
      ),
    );
    if (confirmed == true && titleController.text.trim().isNotEmpty) {
      final steps = List<TemplateStep>.from(_template.steps)
        ..add(TemplateStep(id: _uuid.v4(), title: titleController.text.trim()));
      _persist(_template.copyWith(steps: steps));
    }
  }

  Future<void> _editStep(TemplateStep step) async {
    final titleController = TextEditingController(text: step.title);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Step'),
        content: TextField(
          controller: titleController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Step title'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('SAVE')),
        ],
      ),
    );
    if (confirmed == true && titleController.text.trim().isNotEmpty) {
      _replaceStep(step.id, TemplateStep(id: step.id, title: titleController.text.trim(), fields: step.fields));
    }
  }

  Future<void> _deleteStep(TemplateStep step) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Step'),
        content: Text('Delete step "${step.title}" and its ${step.fields.length} field(s)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('DELETE')),
        ],
      ),
    );
    if (confirmed == true) {
      final steps = _template.steps.where((s) => s.id != step.id).toList();
      _persist(_template.copyWith(steps: steps));
    }
  }

  Future<void> _deleteField(TemplateStep step, TemplateField field) async {
    final fields = step.fields.where((f) => f.id != field.id).toList();
    _replaceStep(step.id, step.copyWithFields(fields));
  }

  Future<void> _showFieldEditor(TemplateStep step, {TemplateField? existing}) async {
    final labelController = TextEditingController(text: existing?.label ?? '');
    final helpController = TextEditingController(text: existing?.helpText ?? '');
    final prefixController = TextEditingController(
        text: existing?.prefix ?? (existing?.type == FieldType.currency ? 'RM' : ''));
    final optionController = TextEditingController();
    final repeatCountController =
        TextEditingController(text: '${existing?.repeatCount ?? 3}');

    FieldType type = existing?.type ?? FieldType.text;
    var required = existing?.required ?? true;
    final options = List<String>.from(existing?.options ?? []);
    final repeatLabels = List<String>.from(existing?.repeatLabels ?? []);
    final subFields = List<TemplateField>.from(existing?.subFields ?? []);

    final result = await showModalBottomSheet<TemplateField>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(existing == null ? 'Add Field' : 'Edit Field',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: labelController,
                  decoration: const InputDecoration(labelText: 'Label', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<FieldType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                  items: FieldType.values
                      .map((t) => DropdownMenuItem(value: t, child: Text(fieldTypeLabel(t))))
                      .toList(),
                  onChanged: (v) => setSheetState(() => type = v ?? type),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Required'),
                  value: required,
                  onChanged: (v) => setSheetState(() => required = v),
                ),
                TextField(
                  controller: helpController,
                  decoration: const InputDecoration(
                      labelText: 'Help text (optional)', border: OutlineInputBorder()),
                ),
                if (type == FieldType.currency) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: prefixController,
                    decoration: const InputDecoration(
                        labelText: 'Prefix (e.g. RM)', border: OutlineInputBorder()),
                  ),
                ],
                if (type == FieldType.dropdown) ...[
                  const SizedBox(height: 16),
                  const Text('Options', style: TextStyle(fontWeight: FontWeight.w600)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final o in options)
                        Chip(
                          label: Text(o),
                          onDeleted: () => setSheetState(() => options.remove(o)),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: optionController,
                          decoration: const InputDecoration(hintText: 'Add option'),
                          onSubmitted: (v) {
                            if (v.trim().isEmpty) return;
                            setSheetState(() {
                              options.add(v.trim());
                              optionController.clear();
                            });
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle),
                        onPressed: () {
                          if (optionController.text.trim().isEmpty) return;
                          setSheetState(() {
                            options.add(optionController.text.trim());
                            optionController.clear();
                          });
                        },
                      ),
                    ],
                  ),
                ],
                if (type == FieldType.repeatingGroup) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: repeatCountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Number of repeats (e.g. 3 for 3 months)',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  const Text('Repeat labels (optional — defaults to "Label 1", "Label 2"...)',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  for (var i = 0; i < (int.tryParse(repeatCountController.text) ?? 0); i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: TextField(
                        decoration: InputDecoration(hintText: 'Repeat ${i + 1} label'),
                        controller: TextEditingController(
                            text: i < repeatLabels.length ? repeatLabels[i] : ''),
                        onChanged: (v) => setSheetState(() {
                          while (repeatLabels.length <= i) {
                            repeatLabels.add('');
                          }
                          repeatLabels[i] = v;
                        }),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Text('Sub-fields (repeated each time)',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  for (final sub in subFields)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(sub.label),
                      subtitle: Text(fieldTypeLabel(sub.type)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => setSheetState(() => subFields.remove(sub)),
                      ),
                      onTap: () async {
                        final updated = await _showSubFieldEditor(existing: sub);
                        if (updated != null) {
                          setSheetState(() {
                            final i = subFields.indexOf(sub);
                            subFields[i] = updated;
                          });
                        }
                      },
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        final added = await _showSubFieldEditor();
                        if (added != null) setSheetState(() => subFields.add(added));
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Add Sub-field'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      if (labelController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Label is required')),
                        );
                        return;
                      }
                      if (type == FieldType.dropdown && options.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Add at least one option')),
                        );
                        return;
                      }
                      if (type == FieldType.repeatingGroup && subFields.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Add at least one sub-field')),
                        );
                        return;
                      }
                      Navigator.pop(
                        context,
                        TemplateField(
                          id: existing?.id ?? _uuid.v4(),
                          label: labelController.text.trim(),
                          type: type,
                          required: required,
                          helpText: helpController.text.trim().isEmpty ? null : helpController.text.trim(),
                          options: type == FieldType.dropdown ? options : null,
                          prefix: type == FieldType.currency
                              ? (prefixController.text.trim().isEmpty ? null : prefixController.text.trim())
                              : null,
                          repeatCount:
                              type == FieldType.repeatingGroup ? int.tryParse(repeatCountController.text) ?? 0 : null,
                          repeatLabels: type == FieldType.repeatingGroup && repeatLabels.any((l) => l.isNotEmpty)
                              ? repeatLabels
                              : null,
                          subFields: type == FieldType.repeatingGroup ? subFields : null,
                        ),
                      );
                    },
                    child: const Text('SAVE FIELD'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );

    if (result != null) {
      final fields = List<TemplateField>.from(step.fields);
      final existingIndex = existing != null ? fields.indexWhere((f) => f.id == existing.id) : -1;
      if (existingIndex != -1) {
        fields[existingIndex] = result;
      } else {
        fields.add(result);
      }
      _replaceStep(step.id, step.copyWithFields(fields));
    }
  }

  Future<TemplateField?> _showSubFieldEditor({TemplateField? existing}) async {
    final labelController = TextEditingController(text: existing?.label ?? '');
    final prefixController = TextEditingController(text: existing?.prefix ?? '');
    var type = existing?.type ?? FieldType.number;

    return showDialog<TemplateField>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Sub-field' : 'Edit Sub-field'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Label'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<FieldType>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: _simpleFieldTypes
                    .map((t) => DropdownMenuItem(value: t, child: Text(fieldTypeLabel(t))))
                    .toList(),
                onChanged: (v) => setDialogState(() => type = v ?? type),
              ),
              if (type == FieldType.currency) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: prefixController,
                  decoration: const InputDecoration(labelText: 'Prefix (e.g. RM)'),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
            ElevatedButton(
              onPressed: () {
                if (labelController.text.trim().isEmpty) return;
                Navigator.pop(
                  context,
                  TemplateField(
                    id: existing?.id ?? _uuid.v4(),
                    label: labelController.text.trim(),
                    type: type,
                    prefix: type == FieldType.currency
                        ? (prefixController.text.trim().isEmpty ? null : prefixController.text.trim())
                        : null,
                  ),
                );
              },
              child: const Text('SAVE'),
            ),
          ],
        ),
      ),
    );
  }
}

extension on TemplateStep {
  TemplateStep copyWithFields(List<TemplateField> fields) {
    return TemplateStep(id: id, title: title, subtitle: subtitle, fields: fields);
  }
}
