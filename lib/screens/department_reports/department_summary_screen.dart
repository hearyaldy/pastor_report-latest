// lib/screens/department_reports/department_summary_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/quarterly_department_report_service.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/department_report_aggregator.dart';
import 'package:pastor_report/utils/department_report_formatting.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/screens/department_reports/department_report_pdf_preview_screen.dart';
import 'package:pastor_report/services/department_report_pdf_service.dart';

/// Consolidated, read-only view of every submitted report for one
/// department/year/quarter — generic totals plus a per-church breakdown.
/// Works for any [DepartmentReportTemplate] with no extra code.
class DepartmentSummaryScreen extends StatefulWidget {
  final DepartmentReportTemplate template;
  final int year;
  final int quarter;
  final String? districtId;
  final String? missionId;

  const DepartmentSummaryScreen({
    super.key,
    required this.template,
    required this.year,
    required this.quarter,
    this.districtId,
    this.missionId,
  }) : assert(districtId != null || missionId != null,
            'Summary needs either a districtId or a missionId scope');

  @override
  State<DepartmentSummaryScreen> createState() => _DepartmentSummaryScreenState();
}

class _DepartmentSummaryScreenState extends State<DepartmentSummaryScreen> {
  final _service = QuarterlyDepartmentReportService();
  StreamSubscription<List<QuarterlyDepartmentReport>>? _sub;
  List<QuarterlyDepartmentReport> _reports = [];
  List<Church> _churches = [];
  bool _isLoading = true;
  String? _loadError;
  String _searchQuery = '';

  List<QuarterlyDepartmentReport> get _filteredReports {
    if (_searchQuery.isEmpty) return _reports;
    final query = _searchQuery.toLowerCase();
    return _reports
        .where((r) =>
            r.churchName.toLowerCase().contains(query) ||
            r.submittedByName.toLowerCase().contains(query))
        .toList();
  }

  List<Church> get _missingChurches {
    final submittedChurchIds = _reports.map((r) => r.churchId).toSet();
    return _churches.where((c) => !submittedChurchIds.contains(c.id)).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final churches = widget.districtId != null
          ? await ChurchService.instance.getChurchesByDistrict(widget.districtId!)
          : await ChurchService.instance.getChurchesByMissionId(widget.missionId!);

      final stream = widget.districtId != null
          ? _service.streamReportsByDistrict(widget.districtId!, widget.year, widget.quarter)
          : _service.streamReportsByMission(widget.missionId!, widget.year, widget.quarter);

      if (!mounted) return;
      setState(() {
        _churches = churches;
        _isLoading = false;
      });

      _sub = stream.listen((reports) {
        if (!mounted) return;
        setState(() {
          _reports = reports.where((r) => r.departmentKey == widget.template.key).toList();
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load: $e';
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aggregate = aggregateReports(
      template: widget.template,
      reports: _reports,
      totalChurches: _churches.length,
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
        title: Text('${widget.template.name} — Summary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'Print / Save as PDF',
            onPressed: _isLoading ? null : _openPdfPreview,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : WebWrapper(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Q${widget.quarter} ${widget.year}',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  _buildHeaderCard(aggregate),
                  const SizedBox(height: 16),
                  _buildTotalsCard(aggregate),
                  const SizedBox(height: 16),
                  _buildPerChurchCard(),
                ],
              ),
            ),
    );
  }

  Widget _buildHeaderCard(TemplateAggregate aggregate) {
    final ratio = aggregate.totalChurches == 0
        ? 0.0
        : aggregate.submittedCount / aggregate.totalChurches;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${aggregate.submittedCount} of ${aggregate.totalChurches} churches submitted',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: AppColors.primaryLight.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalsCard(TemplateAggregate aggregate) {
    if (aggregate.fields.isEmpty) return const SizedBox.shrink();

    // Group by repeatLabel so a repeatingGroup's months stay together,
    // with plain (non-repeating) fields in their own ungrouped section.
    final grouped = <String, List<FieldAggregate>>{};
    for (final f in aggregate.fields) {
      grouped.putIfAbsent(f.repeatLabel ?? '', () => []).add(f);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Totals', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            for (final entry in grouped.entries) ...[
              if (entry.key.isNotEmpty) ...[
                Text(entry.key,
                    style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryLight)),
                const SizedBox(height: 4),
              ],
              for (final f in entry.value) _buildFieldAggregateRow(f),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFieldAggregateRow(FieldAggregate f) {
    String valueText;
    if (f.total != null) {
      final prefix = f.prefix != null ? '${f.prefix} ' : '';
      valueText = f.type == FieldType.currency
          ? '$prefix${f.total!.toStringAsFixed(2)}'
          : '${f.total}';
    } else if (f.trueCount != null) {
      valueText = '${f.trueCount}';
    } else if (f.tally != null && f.tally!.isNotEmpty) {
      valueText = f.tally!.entries.map((e) => '${e.key}: ${e.value}').join(', ');
    } else {
      return const SizedBox.shrink(); // text fields aren't aggregated
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(f.label)),
          Text(valueText, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildPerChurchCard() {
    final filtered = _filteredReports;
    final missing = _missingChurches;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('By Church', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            if (_reports.isNotEmpty)
              TextField(
                decoration: InputDecoration(
                  hintText: 'Search church or submitter...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (value) => setState(() => _searchQuery = value),
              ),
            if (_reports.isNotEmpty) const SizedBox(height: 8),
            if (_reports.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No submissions yet.'),
              )
            else if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No submissions match this search.'),
              ),
            for (final report in filtered) _buildChurchTile(report),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Churches without a submission (${missing.length})',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                children: [
                  for (final church in missing)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const SizedBox(width: 16),
                          Expanded(child: Text(church.churchName, style: const TextStyle(fontSize: 13))),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChurchTile(QuarterlyDepartmentReport report) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(report.churchName, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('Submitted by ${report.submittedByName}'),
      children: [
        for (final row in displayRowsForReport(widget.template, report))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(row.key, style: const TextStyle(fontSize: 13))),
                Text(row.value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
      ],
    );
  }

  void _openPdfPreview() {
    final aggregate = aggregateReports(
      template: widget.template,
      reports: _reports,
      totalChurches: _churches.length,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DepartmentReportPdfPreviewScreen(
          title: '${widget.template.name} Summary',
          fileName:
              '${widget.template.key}_summary_${widget.year}_Q${widget.quarter}.pdf',
          buildPdf: (_) => DepartmentReportPdfService.instance.buildSummaryPdfBytes(
            template: widget.template,
            aggregate: aggregate,
            reports: _reports,
            year: widget.year,
            quarter: widget.quarter,
          ),
        ),
      ),
    );
  }
}
