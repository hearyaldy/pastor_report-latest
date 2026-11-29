// lib/screens/department_reports/dynamic_report_form_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/quarterly_department_report_provider.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/license_gate.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

/// Google-Forms-style filler: one [TemplateStep] per screen, with a
/// progress bar and Back/Next (Submit on the last step). Renders any
/// [DepartmentReportTemplate] generically — no code change is needed to
/// fill a brand-new department, only to add a genuinely new [FieldType].
class DynamicReportFormScreen extends StatefulWidget {
  final DepartmentReportTemplate template;
  final Church church;
  final int year;
  final int quarter;
  final QuarterlyDepartmentReport? existingReport;

  const DynamicReportFormScreen({
    super.key,
    required this.template,
    required this.church,
    required this.year,
    required this.quarter,
    this.existingReport,
  });

  @override
  State<DynamicReportFormScreen> createState() => _DynamicReportFormScreenState();
}

class _DynamicReportFormScreenState extends State<DynamicReportFormScreen> {
  final _pageController = PageController();
  final Map<String, TextEditingController> _textControllers = {};
  final Map<String, bool> _checkboxValues = {};
  final Map<String, String?> _dropdownValues = {};
  final Map<String, String?> _errors = {};

  int _currentStep = 0;
  bool _isSubmitting = false;
  bool _isDirty = false;
  bool _submitted = false;

  List<TemplateStep> get _steps => widget.template.steps;

  @override
  void initState() {
    super.initState();
    for (final field in widget.template.allFields) {
      _initField(field, widget.existingReport?.values[field.id]);
    }
  }

  Future<bool> _confirmDiscard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved answers?'),
        content: const Text('Your changes to this report have not been submitted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('DISCARD', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  void _clearForm() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear form'),
        content: const Text('Clear all answers in this form? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('CLEAR', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      for (final c in _textControllers.values) {
        c.clear();
      }
      for (final key in _checkboxValues.keys) {
        _checkboxValues[key] = false;
      }
      for (final key in _dropdownValues.keys) {
        _dropdownValues[key] = null;
      }
      _errors.clear();
      _currentStep = 0;
      _isDirty = true;
    });
    _pageController.jumpToPage(0);
  }

  @override
  void dispose() {
    for (final c in _textControllers.values) {
      c.dispose();
    }
    _pageController.dispose();
    super.dispose();
  }

  String _groupKey(String groupId, int index, String subId) => '$groupId|$index|$subId';

  void _initField(TemplateField field, dynamic existingValue) {
    if (field.type == FieldType.repeatingGroup) {
      final count = field.repeatCount ?? 0;
      final subFields = field.subFields ?? [];
      final existingList = existingValue is List ? existingValue : const [];
      for (var i = 0; i < count; i++) {
        final entry = i < existingList.length ? existingList[i] : null;
        for (final sub in subFields) {
          final subExisting = entry is Map ? entry[sub.id] : null;
          _initSimpleField(_groupKey(field.id, i, sub.id), sub.type, subExisting);
        }
      }
    } else {
      _initSimpleField(field.id, field.type, existingValue);
    }
  }

  void _initSimpleField(String key, FieldType type, dynamic existingValue) {
    switch (type) {
      case FieldType.text:
        _textControllers[key] = TextEditingController(text: existingValue?.toString() ?? '');
      case FieldType.number:
        final n = existingValue is num ? existingValue.toInt() : int.tryParse('$existingValue');
        _textControllers[key] = TextEditingController(text: n != null ? '$n' : '');
      case FieldType.currency:
        final n = existingValue is num
            ? existingValue.toDouble()
            : double.tryParse('$existingValue');
        _textControllers[key] = TextEditingController(text: n != null ? n.toStringAsFixed(2) : '');
      case FieldType.checkbox:
        _checkboxValues[key] = existingValue == true;
      case FieldType.dropdown:
        _dropdownValues[key] = existingValue?.toString();
      case FieldType.repeatingGroup:
        return; // one level of nesting only — never reached recursively
    }
    _textControllers[key]?.addListener(() => _isDirty = true);
  }

  String? _validateSimpleField(String key, TemplateField field) {
    switch (field.type) {
      case FieldType.text:
        final v = _textControllers[key]?.text ?? '';
        if (field.required && v.trim().isEmpty) return 'Required';
        return null;
      case FieldType.number:
        final v = (_textControllers[key]?.text ?? '').trim();
        if (v.isEmpty) return field.required ? 'Required' : null;
        final n = int.tryParse(v);
        if (n == null || n < 0) return 'Enter a valid non-negative number';
        return null;
      case FieldType.currency:
        final v = (_textControllers[key]?.text ?? '').trim();
        if (v.isEmpty) return field.required ? 'Required' : null;
        final n = double.tryParse(v);
        if (n == null || n < 0) return 'Enter a valid amount';
        return null;
      case FieldType.checkbox:
        return null;
      case FieldType.dropdown:
        final v = _dropdownValues[key];
        if (field.required && (v == null || v.isEmpty)) return 'Required';
        return null;
      case FieldType.repeatingGroup:
        return null; // validated via its subFields
    }
  }

  bool _validateStep(TemplateStep step) {
    var allValid = true;
    for (final field in step.fields) {
      if (field.type == FieldType.repeatingGroup) {
        final count = field.repeatCount ?? 0;
        final subFields = field.subFields ?? [];
        for (var i = 0; i < count; i++) {
          for (final sub in subFields) {
            final key = _groupKey(field.id, i, sub.id);
            final err = _validateSimpleField(key, sub);
            _errors[key] = err;
            if (err != null) allValid = false;
          }
        }
      } else {
        final err = _validateSimpleField(field.id, field);
        _errors[field.id] = err;
        if (err != null) allValid = false;
      }
    }
    return allValid;
  }

  dynamic _readSimpleValue(String key, FieldType type) {
    switch (type) {
      case FieldType.text:
        return _textControllers[key]?.text.trim() ?? '';
      case FieldType.number:
        return int.tryParse((_textControllers[key]?.text ?? '').trim()) ?? 0;
      case FieldType.currency:
        return double.tryParse((_textControllers[key]?.text ?? '').trim()) ?? 0.0;
      case FieldType.checkbox:
        return _checkboxValues[key] ?? false;
      case FieldType.dropdown:
        return _dropdownValues[key];
      case FieldType.repeatingGroup:
        return null;
    }
  }

  Map<String, dynamic> _buildValues() {
    final values = <String, dynamic>{};
    for (final field in widget.template.allFields) {
      if (field.type == FieldType.repeatingGroup) {
        final count = field.repeatCount ?? 0;
        final subFields = field.subFields ?? [];
        final list = <Map<String, dynamic>>[];
        for (var i = 0; i < count; i++) {
          final entry = <String, dynamic>{};
          for (final sub in subFields) {
            entry[sub.id] = _readSimpleValue(_groupKey(field.id, i, sub.id), sub.type);
          }
          list.add(entry);
        }
        values[field.id] = list;
      } else {
        values[field.id] = _readSimpleValue(field.id, field.type);
      }
    }
    return values;
  }

  void _goNext() {
    setState(() {
      if (!_validateStep(_steps[_currentStep])) {
        HapticFeedback.lightImpact();
        return;
      }
      if (_currentStep < _steps.length - 1) {
        _currentStep++;
        _pageController.animateToPage(_currentStep,
            duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
      }
    });
  }

  void _goBack() {
    if (_currentStep == 0) return;
    setState(() {
      _currentStep--;
      _pageController.animateToPage(_currentStep,
          duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
    });
  }

  Future<void> _submit() async {
    var allValid = true;
    for (final step in _steps) {
      if (!_validateStep(step)) allValid = false;
    }
    if (!allValid) {
      // Jump back to the first step with an error so it's visible.
      final firstInvalidStep = _steps.indexWhere(
          (s) => s.fields.any((f) => _stepHasError(f)));
      if (firstInvalidStep != -1 && firstInvalidStep != _currentStep) {
        setState(() => _currentStep = firstInvalidStep);
        _pageController.jumpToPage(firstInvalidStep);
      } else {
        setState(() {});
      }
      HapticFeedback.lightImpact();
      return;
    }

    // Only a genuinely new submission for this period is gated — editing an
    // existing one keeps working even on a lapsed license.
    if (widget.existingReport == null && !await canSubmitNewReport(context)) {
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final user = context.read<AuthProvider>().user;
      if (user == null) throw Exception('User not authenticated');

      final now = DateTime.now();
      final existing = widget.existingReport;
      final report = QuarterlyDepartmentReport(
        id: QuarterlyDepartmentReport.buildId(
          churchId: widget.church.id,
          year: widget.year,
          quarter: widget.quarter,
          departmentKey: widget.template.key,
        ),
        churchId: widget.church.id,
        churchName: widget.church.churchName,
        districtId: widget.church.districtId ?? user.district ?? '',
        missionId: widget.church.missionId ?? user.mission,
        year: widget.year,
        quarter: widget.quarter,
        templateId: widget.template.id,
        departmentKey: widget.template.key,
        departmentName: widget.template.name,
        submittedBy: existing?.submittedBy ?? user.uid,
        submittedByName: existing?.submittedByName ?? user.displayName,
        submittedAt: existing?.submittedAt ?? now,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        editedBy: user.uid,
        values: _buildValues(),
      );

      await context.read<QuarterlyDepartmentReportProvider>().submitReport(report);

      if (mounted) {
        setState(() {
          _submitted = true;
          _isDirty = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving report: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  bool _stepHasError(TemplateField field) {
    if (field.type == FieldType.repeatingGroup) {
      final count = field.repeatCount ?? 0;
      for (var i = 0; i < count; i++) {
        for (final sub in field.subFields ?? <TemplateField>[]) {
          if (_errors[_groupKey(field.id, i, sub.id)] != null) return true;
        }
      }
      return false;
    }
    return _errors[field.id] != null;
  }

  @override
  Widget build(BuildContext context) {
    final isLastStep = _currentStep == _steps.length - 1;

    return PopScope(
      canPop: !_isDirty || _submitted,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final confirmed = await _confirmDiscard();
        if (confirmed && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: AppColors.primaryLight,
          foregroundColor: Colors.white,
          title: Text(widget.template.name),
          elevation: 0,
          actions: [
            if (!_submitted)
              IconButton(
                icon: const Icon(Icons.restart_alt),
                tooltip: 'Clear form',
                onPressed: _clearForm,
              ),
          ],
        ),
        body: WebWrapper(
          child: _submitted ? _buildConfirmation() : _buildFillerBody(isLastStep),
        ),
      ),
    );
  }

  Widget _buildFillerBody(bool isLastStep) {
    return Column(
      children: [
        _buildHeader(),
        LinearProgressIndicator(
          value: (_currentStep + 1) / _steps.length,
          backgroundColor: AppColors.primaryLight.withValues(alpha: 0.15),
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
          minHeight: 6,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('* Indicates required question',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _steps.length,
            itemBuilder: (context, index) => _buildStepPage(_steps[index]),
          ),
        ),
        _buildNavBar(isLastStep),
      ],
    );
  }

  Widget _buildConfirmation() {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle, size: 72, color: Colors.green.shade600),
            const SizedBox(height: 16),
            Text(
              widget.existingReport == null
                  ? 'Your response has been recorded'
                  : 'Your response has been updated',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '${widget.church.churchName} · Q${widget.quarter} ${widget.year}',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'You can reopen this report to view, edit, or print the saved response.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Back to Reports'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      color: AppColors.primaryLight,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.church.churchName,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).cardColor),
                ),
                Text('Q${widget.quarter} ${widget.year}',
                    style: const TextStyle(fontSize: 14, color: Colors.white70)),
              ],
            ),
          ),
          Text(
            'Step ${_currentStep + 1} of ${_steps.length}',
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildStepPage(TemplateStep step) {
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(step.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          if (step.subtitle != null && step.subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(step.subtitle!,
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 20),
          for (final field in step.fields) ...[
            _buildField(field),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  Widget _buildNavBar(bool isLastStep) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
              color: Theme.of(context).shadowColor.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, -2)),
        ],
      ),
      child: Row(
        children: [
          if (_currentStep > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _isSubmitting ? null : _goBack,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('BACK'),
              ),
            ),
          if (_currentStep > 0) const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : (isLastStep ? _submit : _goNext),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 3, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                    )
                  : Text(isLastStep
                      ? (widget.existingReport == null ? 'SUBMIT' : 'UPDATE')
                      : 'NEXT'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField(TemplateField field) {
    switch (field.type) {
      case FieldType.text:
        return _textInput(field.id, field, keyboardType: TextInputType.text);
      case FieldType.number:
        return _textInput(field.id, field, keyboardType: TextInputType.number);
      case FieldType.currency:
        return _textInput(field.id, field,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            prefixText: field.prefix != null ? '${field.prefix} ' : null);
      case FieldType.checkbox:
        return _checkboxInput(field.id, field);
      case FieldType.dropdown:
        return _dropdownInput(field.id, field);
      case FieldType.repeatingGroup:
        return _repeatingGroupInput(field);
    }
  }

  Widget _textInput(
    String key,
    TemplateField field, {
    required TextInputType keyboardType,
    String? prefixText,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color: Theme.of(context).shadowColor.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: TextFormField(
        controller: _textControllers[key],
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: field.label + (field.required ? ' *' : ''),
          helperText: field.helpText,
          prefixText: prefixText,
          errorText: _errors[key],
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        onChanged: (_) {
          if (_errors[key] != null) setState(() => _errors[key] = null);
        },
      ),
    );
  }

  Widget _checkboxInput(String key, TemplateField field) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: CheckboxListTile(
        title: Text(field.label),
        subtitle: field.helpText != null ? Text(field.helpText!) : null,
        value: _checkboxValues[key] ?? false,
        onChanged: (v) => setState(() {
          _checkboxValues[key] = v ?? false;
          _isDirty = true;
        }),
        controlAffinity: ListTileControlAffinity.leading,
      ),
    );
  }

  Widget _dropdownInput(String key, TemplateField field) {
    return DropdownButtonFormField<String>(
      initialValue: _dropdownValues[key],
      decoration: InputDecoration(
        labelText: field.label + (field.required ? ' *' : ''),
        helperText: field.helpText,
        errorText: _errors[key],
        filled: true,
        fillColor: Theme.of(context).cardColor,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      items: (field.options ?? [])
          .map((o) => DropdownMenuItem(value: o, child: Text(o)))
          .toList(),
      onChanged: (v) => setState(() {
        _dropdownValues[key] = v;
        _errors[key] = null;
        _isDirty = true;
      }),
    );
  }

  Widget _repeatingGroupInput(TemplateField field) {
    final count = field.repeatCount ?? 0;
    final subFields = field.subFields ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(field.label, style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryLight)),
        const SizedBox(height: 12),
        for (var i = 0; i < count; i++) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                    color: Theme.of(context).shadowColor.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (field.repeatLabels != null && i < field.repeatLabels!.length)
                      ? field.repeatLabels![i]
                      : '${field.label} ${i + 1}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                for (var j = 0; j < subFields.length; j += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(child: _groupSubField(field.id, i, subFields[j])),
                        if (j + 1 < subFields.length) ...[
                          const SizedBox(width: 8),
                          Expanded(child: _groupSubField(field.id, i, subFields[j + 1])),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _groupSubField(String groupId, int index, TemplateField sub) {
    final key = _groupKey(groupId, index, sub.id);
    final keyboardType = sub.type == FieldType.currency
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.number;

    return TextFormField(
      controller: _textControllers[key],
      keyboardType: keyboardType,
      decoration: InputDecoration(
        hintText: sub.label,
        prefixText: sub.prefix != null ? '${sub.prefix} ' : null,
        errorText: _errors[key],
        isDense: true,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      ),
      onChanged: (_) {
        if (_errors[key] != null) setState(() => _errors[key] = null);
      },
    );
  }
}
