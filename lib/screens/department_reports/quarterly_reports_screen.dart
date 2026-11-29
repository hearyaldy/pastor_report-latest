import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/department_report_template_provider.dart';
import 'package:pastor_report/providers/quarterly_department_report_provider.dart';
import 'package:pastor_report/screens/department_reports/department_report_pdf_preview_screen.dart';
import 'package:pastor_report/screens/department_reports/department_summary_screen.dart';
import 'package:pastor_report/screens/department_reports/dynamic_report_form_screen.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/department_report_pdf_service.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class QuarterlyReportsScreen extends StatefulWidget {
  const QuarterlyReportsScreen({super.key});

  @override
  State<QuarterlyReportsScreen> createState() =>
      _QuarterlyReportsScreenState();
}

class _QuarterlyReportsScreenState extends State<QuarterlyReportsScreen> {
  late int _year;
  late int _quarter;
  Future<List<Church>>? _churchesFuture;
  String? _districtId;
  String? _selectedChurchId;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _quarter = ((now.month - 1) ~/ 3) + 1;

    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  void _loadData() {
    final user = context.read<AuthProvider>().user;
    final districtId = user?.district;

    context.read<DepartmentReportTemplateProvider>().listenAll();

    if (districtId == null || districtId.isEmpty) return;

    _districtId = districtId;
    context
        .read<QuarterlyDepartmentReportProvider>()
        .loadDistrictReports(districtId, _year, _quarter);
    setState(() {
      _churchesFuture = ChurchService.instance.getChurchesByDistrict(districtId);
    });
  }

  void _onYearOrQuarterChanged() {
    final districtId = _districtId;
    if (districtId == null) return;
    context
        .read<QuarterlyDepartmentReportProvider>()
        .loadDistrictReports(districtId, _year, _quarter);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
        title: const Text('Quarterly Department Reports'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart),
            tooltip: 'Summary',
            onPressed: _districtId == null ? null : _showTemplatePickerForSummary,
          ),
        ],
      ),
      body: _districtId == null || _districtId!.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No district is assigned to your account, so churches cannot be listed.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : WebWrapper(
              child: FutureBuilder<List<Church>>(
                future: _churchesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Error loading churches: ${snapshot.error}'));
                  }
                  final churches = snapshot.data ?? [];
                  if (churches.isEmpty) {
                    return const Center(child: Text('No churches found in your district.'));
                  }

                  _selectedChurchId ??= churches.first.id;
                  final selectedChurch = churches.firstWhere(
                    (c) => c.id == _selectedChurchId,
                    orElse: () => churches.first,
                  );

                  return Column(
                    children: [
                      _buildSelectorCard(churches, selectedChurch),
                      Expanded(child: _buildDepartmentCards(selectedChurch)),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _buildSelectorCard(List<Church> churches, Church selectedChurch) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _year,
                  decoration: const InputDecoration(
                    labelText: 'Year',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  items: [
                    for (var y = DateTime.now().year - 1; y <= DateTime.now().year + 1; y++)
                      DropdownMenuItem(value: y, child: Text('$y')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _year = value);
                    _onYearOrQuarterChanged();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _quarter,
                  decoration: const InputDecoration(
                    labelText: 'Quarter',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('Q1')),
                    DropdownMenuItem(value: 2, child: Text('Q2')),
                    DropdownMenuItem(value: 3, child: Text('Q3')),
                    DropdownMenuItem(value: 4, child: Text('Q4')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _quarter = value);
                    _onYearOrQuarterChanged();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: selectedChurch.id,
            decoration: InputDecoration(
              labelText: 'Church',
              prefixIcon: Icon(Icons.church_outlined, color: AppColors.primaryLight),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            items: [
              for (final church in churches)
                DropdownMenuItem(value: church.id, child: Text(church.churchName)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _selectedChurchId = value);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDepartmentCards(Church church) {
    final missionId = context.read<AuthProvider>().user?.mission;
    return Consumer<DepartmentReportTemplateProvider>(
      builder: (context, templateProvider, _) {
        final templates = templateProvider.activeTemplatesForMission(missionId);
        if (templateProvider.isLoading && templates.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (templates.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No department reports have been set up yet. Ask an admin to '
                'create one in Department Report Management.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return Consumer<QuarterlyDepartmentReportProvider>(
          builder: (context, reportProvider, _) {
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: templates.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) =>
                  _buildDepartmentCard(church, templates[index], reportProvider),
            );
          },
        );
      },
    );
  }

  Widget _buildDepartmentCard(Church church, DepartmentReportTemplate template,
      QuarterlyDepartmentReportProvider reportProvider) {
    final status = reportProvider.statusFor(church.id, template.key);
    final isSubmitted = status == ReportSubmissionStatus.submitted;
    final statusColor = isSubmitted ? Colors.green.shade700 : Colors.orange.shade800;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isSubmitted ? Icons.check_circle : Icons.schedule,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(template.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  (template.description?.isNotEmpty ?? false)
                      ? template.description!
                      : '${template.steps.length} section(s) · ${template.allFields.length} question(s)',
                  style: TextStyle(
                      fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  isSubmitted ? 'Submitted' : 'Not submitted yet',
                  style: TextStyle(color: statusColor, fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          if (isSubmitted)
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: 'Print / Save as PDF',
              onPressed: () => _exportReportPdf(church, template, reportProvider),
            ),
          ElevatedButton(
            onPressed: () => _openForm(church, template, reportProvider),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryLight,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(isSubmitted ? 'Edit' : 'Create Report'),
          ),
        ],
      ),
    );
  }

  void _exportReportPdf(Church church, DepartmentReportTemplate template,
      QuarterlyDepartmentReportProvider reportProvider) {
    final report = reportProvider.reportFor(church.id, template.key);
    if (report == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DepartmentReportPdfPreviewScreen(
          title: '${template.name} — ${church.churchName}',
          fileName: '${template.key}_${church.id}_${_year}_Q$_quarter.pdf',
          buildPdf: (_) => DepartmentReportPdfService.instance.buildReportPdfBytes(
            template: template,
            report: report,
          ),
        ),
      ),
    );
  }

  Future<void> _openForm(Church church, DepartmentReportTemplate template,
      QuarterlyDepartmentReportProvider reportProvider) async {
    final existingReport = reportProvider.reportFor(church.id, template.key);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DynamicReportFormScreen(
          template: template,
          church: church,
          year: _year,
          quarter: _quarter,
          existingReport: existingReport,
        ),
      ),
    );
  }

  Future<void> _showTemplatePickerForSummary() async {
    final missionId = context.read<AuthProvider>().user?.mission;
    final templates = context
        .read<DepartmentReportTemplateProvider>()
        .activeTemplatesForMission(missionId);
    if (templates.isEmpty) return;

    final selected = await showModalBottomSheet<DepartmentReportTemplate>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('View summary for...', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (final template in templates)
              ListTile(
                title: Text(template.name),
                onTap: () => Navigator.pop(context, template),
              ),
          ],
        ),
      ),
    );

    if (selected != null && mounted && _districtId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => DepartmentSummaryScreen(
            template: selected,
            year: _year,
            quarter: _quarter,
            districtId: _districtId,
          ),
        ),
      );
    }
  }
}
