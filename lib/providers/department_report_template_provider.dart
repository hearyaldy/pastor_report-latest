// lib/providers/department_report_template_provider.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/services/department_report_template_service.dart';

/// Shared by the admin builder (sees every template, active or not) and the
/// District Pastor's chip list (sees only active ones). Both read the same
/// live Firestore stream, so an admin's edit shows up for District Pastors
/// without an app rebuild or redeploy.
class DepartmentReportTemplateProvider with ChangeNotifier {
  final DepartmentReportTemplateService _service = DepartmentReportTemplateService();

  List<DepartmentReportTemplate> _allTemplates = [];
  bool _isLoading = false;
  StreamSubscription<List<DepartmentReportTemplate>>? _subscription;

  List<DepartmentReportTemplate> get allTemplates => _allTemplates;
  List<DepartmentReportTemplate> get activeTemplates =>
      _allTemplates.where((t) => t.isActive).toList();
  bool get isLoading => _isLoading;

  void listenAll() {
    _isLoading = true;
    notifyListeners();
    _subscription?.cancel();
    _subscription = _service.streamAllTemplates().listen((templates) {
      _allTemplates = templates;
      _isLoading = false;
      notifyListeners();
    });
  }

  Future<void> seedDefaultsIfEmpty(String createdBy) {
    return _service.seedDefaultTemplatesIfEmpty(createdBy: createdBy);
  }

  Future<void> addTemplate(DepartmentReportTemplate template) {
    return _service.addTemplate(template);
  }

  Future<void> updateTemplate(DepartmentReportTemplate template) {
    return _service.updateTemplate(template);
  }

  Future<void> deleteTemplate(String templateId) {
    return _service.deleteTemplate(templateId);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
