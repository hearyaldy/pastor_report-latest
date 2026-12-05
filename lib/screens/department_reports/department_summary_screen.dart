import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
// lib/screens/department_reports/department_summary_screen.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart' as excel_pkg;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/quarterly_department_report_service.dart';
import 'package:pastor_report/utils/department_report_aggregator.dart';
import 'package:pastor_report/utils/department_report_formatting.dart';
import 'package:pastor_report/utils/theme_colors.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/screens/department_reports/department_report_pdf_preview_screen.dart';
import 'package:pastor_report/services/department_report_pdf_service.dart';

/// Consolidated, read-only view of every submitted report for one
/// department/year/quarter — generic totals plus a per-church breakdown.
/// Works for any [DepartmentReportTemplate] with no extra code. UI mirrors
/// [AllBorangBReportsScreen] (gradient header, stat cards, filter FAB,
/// expandable report cards) so both mission-wide report browsers feel the
/// same.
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
  }) : assert(
         districtId != null || missionId != null,
         'Summary needs either a districtId or a missionId scope',
       );

  @override
  State<DepartmentSummaryScreen> createState() =>
      _DepartmentSummaryScreenState();
}

class _DepartmentSummaryScreenState extends State<DepartmentSummaryScreen> {
  final _service = QuarterlyDepartmentReportService();
  StreamSubscription<List<QuarterlyDepartmentReport>>? _sub;
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedCards = {};

  List<QuarterlyDepartmentReport> _reports = [];
  List<Church> _churches = [];
  bool _isLoading = true;
  bool _isExporting = false;
  String? _loadError;
  String _searchQuery = '';
  String _sortBy = 'Church (A-Z)';
  bool _isSortExpanded = false;

  List<QuarterlyDepartmentReport> get _filteredReports {
    var filtered = List<QuarterlyDepartmentReport>.from(_reports);

    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered
          .where(
            (r) =>
                r.churchName.toLowerCase().contains(query) ||
                r.submittedByName.toLowerCase().contains(query),
          )
          .toList();
    }

    switch (_sortBy) {
      case 'Church (A-Z)':
        filtered.sort((a, b) => a.churchName.compareTo(b.churchName));
        break;
      case 'Church (Z-A)':
        filtered.sort((a, b) => b.churchName.compareTo(a.churchName));
        break;
      case 'Submitted (Newest)':
        filtered.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
        break;
      case 'Submitted (Oldest)':
        filtered.sort((a, b) => a.submittedAt.compareTo(b.submittedAt));
        break;
    }

    return filtered;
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
          ? await ChurchService.instance.getChurchesByDistrict(
              widget.districtId!,
            )
          : await ChurchService.instance.getChurchesByMissionId(
              widget.missionId!,
            );

      final stream = widget.districtId != null
          ? _service.streamReportsByDistrict(
              widget.districtId!,
              widget.year,
              widget.quarter,
            )
          : _service.streamReportsByMission(
              widget.missionId!,
              widget.year,
              widget.quarter,
            );

      if (!mounted) return;
      setState(() {
        _churches = churches;
        _isLoading = false;
      });

      _sub = stream.listen((reports) {
        if (!mounted) return;
        setState(() {
          _reports = reports
              .where((r) => r.departmentKey == widget.template.key)
              .toList();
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
    _searchController.dispose();
    super.dispose();
  }

  TemplateAggregate get _aggregate => aggregateReports(
    template: widget.template,
    reports: _reports,
    totalChurches: _churches.length,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: WebWrapper(
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    _buildModernAppBar(),
                    if (_isLoading)
                      const SliverFillRemaining(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              _buildInfographics(),
                              const SizedBox(height: 16),
                              _buildActiveFiltersChips(),
                              if (_aggregate.fields.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                _buildTotalsSection(),
                              ],
                            ],
                          ),
                        ),
                      ),
                      _buildReportsList(),
                    ],
                  ],
                ),
              ),
            ),
      floatingActionButton: _isLoading ? null : _buildFilterFAB(),
    );
  }

  Widget _buildModernAppBar() {
    return SliverAppBar(
      expandedHeight: 120,
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: context.colors.primary,
      actions: [
        IconButton(
          icon: const Icon(Icons.picture_as_pdf_outlined),
          tooltip: 'Print / Save as PDF',
          onPressed: _isLoading ? null : _openPdfPreview,
        ),
        IconButton(
          icon: _isExporting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.file_download_outlined),
          tooltip: 'Export to Excel',
          onPressed: _isLoading || _isExporting ? null : _exportSummaryToExcel,
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.colors.primary,
                context.colors.withAlpha(context.colors.primary, 0.8),
                context.colors.primaryContainer,
              ],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(56, 20, 96, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    widget.template.name,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: context.colors.onPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Q${widget.quarter} ${widget.year} • Submitted reports only',
                    style: TextStyle(
                      fontSize: 14,
                      color: context.colors.withAlpha(
                        context.colors.onPrimary,
                        0.9,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        titlePadding: const EdgeInsets.only(left: 56, bottom: 16),
      ),
    );
  }

  Widget _buildInfographics() {
    final aggregate = _aggregate;
    final highlightFields = aggregate.fields
        .where((f) => f.total != null)
        .take(2)
        .toList();

    return Column(
      children: [
        ResponsiveCardGrid(
          minCardWidth: 130,
          maxColumns: 2,
          children: [
            _buildStatCard(
              'Submitted',
              '${aggregate.submittedCount}/${aggregate.totalChurches}',
              Icons.fact_check,
              context.colors.primary,
            ),
            _buildStatCard(
              'Missing',
              '${_missingChurches.length}',
              Icons.error_outline,
              Colors.orange,
            ),
          ],
        ),
        if (highlightFields.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < highlightFields.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    highlightFields[i].label,
                    _formatAggregateValue(highlightFields[i]),
                    Icons.bar_chart,
                    Colors.teal,
                  ),
                ),
              ],
              if (highlightFields.length == 1)
                const Expanded(child: SizedBox()),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
  ) => StatisticCard(
    label: label,
    value: value,
    icon: icon,
    accent: color,
    valueFontSize: 32,
  );

  Widget _buildActiveFiltersChips() {
    final activeFilters = <Widget>[];

    if (_searchQuery.isNotEmpty) {
      activeFilters.add(
        _buildFilterChip('Search: $_searchQuery', () {
          setState(() {
            _searchQuery = '';
            _searchController.clear();
          });
        }),
      );
    }

    if (_sortBy != 'Church (A-Z)') {
      activeFilters.add(
        _buildFilterChip('Sort: $_sortBy', () {
          setState(() => _sortBy = 'Church (A-Z)');
        }),
      );
    }

    if (activeFilters.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.filter_list,
              size: 16,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Active Filters',
              style: TextStyle(
                fontSize: 12,
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () {
                setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                  _sortBy = 'Church (A-Z)';
                });
              },
              child: Text(
                'Clear All',
                style: TextStyle(fontSize: 12, color: context.colors.error),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: activeFilters),
      ],
    );
  }

  Widget _buildFilterChip(String label, VoidCallback onDelete) {
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      deleteIcon: Icon(
        Icons.close,
        size: 16,
        color: context.colors.textSecondary,
      ),
      onDeleted: onDelete,
      backgroundColor: context.colors.withAlpha(context.colors.primary, 0.1),
      side: BorderSide(
        color: context.colors.withAlpha(context.colors.primary, 0.3),
      ),
    );
  }

  Widget _buildFilterFAB() {
    final hasActiveFilters =
        _searchQuery.isNotEmpty || _sortBy != 'Church (A-Z)';

    return FloatingActionButton.extended(
      onPressed: _showFiltersBottomSheet,
      backgroundColor: context.colors.primary,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.filter_list, color: context.colors.onPrimary),
          if (hasActiveFilters)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.primary, width: 1.5),
                ),
              ),
            ),
        ],
      ),
      label: Text('Filters', style: TextStyle(color: context.colors.onPrimary)),
    );
  }

  void _showFiltersBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => StatefulBuilder(
          builder: (context, setSheetState) => Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.colors.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Icon(
                      Icons.filter_list,
                      color: context.colors.primary,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Filter Reports',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    children: [
                      _buildSearchBar(),
                      const SizedBox(height: 16),
                      _buildSortFilter(setSheetState),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.check),
                    label: const Text('Apply Filters'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.colors.primary,
                      foregroundColor: context.colors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search by church or submitter...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        filled: true,
        fillColor: Theme.of(context).inputDecorationTheme.fillColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (value) => setState(() => _searchQuery = value),
    );
  }

  Widget _buildSortFilter(void Function(void Function()) setSheetState) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () =>
                setSheetState(() => _isSortExpanded = !_isSortExpanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.sort, color: context.colors.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sort Reports By',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    _sortBy,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.colors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _isSortExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: context.colors.primary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (_isSortExpanded) ...[
            Divider(height: 1, color: context.colors.outline),
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButtonFormField<String>(
                initialValue: _sortBy,
                decoration: InputDecoration(
                  labelText: 'Sort By',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: context.colors.background,
                  prefixIcon: const Icon(Icons.sort_by_alpha),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                isExpanded: true,
                items: const [
                  DropdownMenuItem(
                    value: 'Church (A-Z)',
                    child: Text('Church (A-Z)'),
                  ),
                  DropdownMenuItem(
                    value: 'Church (Z-A)',
                    child: Text('Church (Z-A)'),
                  ),
                  DropdownMenuItem(
                    value: 'Submitted (Newest)',
                    child: Text('Submitted (Newest First)'),
                  ),
                  DropdownMenuItem(
                    value: 'Submitted (Oldest)',
                    child: Text('Submitted (Oldest First)'),
                  ),
                ],
                onChanged: (value) {
                  setSheetState(() {});
                  setState(() => _sortBy = value!);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTotalsSection() {
    final aggregate = _aggregate;
    final grouped = <String, List<FieldAggregate>>{};
    for (final f in aggregate.fields) {
      grouped.putIfAbsent(f.repeatLabel ?? '', () => []).add(f);
    }

    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          title: Row(
            children: [
              Icon(
                Icons.summarize_outlined,
                color: context.colors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Totals Breakdown',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: context.colors.primary,
                ),
              ),
            ],
          ),
          children: [
            for (final entry in grouped.entries) ...[
              if (entry.key.isNotEmpty) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    entry.key,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.colors.primary,
                    ),
                  ),
                ),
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
    final valueText = _formatAggregateValue(f);
    if (valueText.isEmpty) return const SizedBox.shrink();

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

  String _formatAggregateValue(FieldAggregate f) {
    if (f.total != null) {
      final prefix = f.prefix != null ? '${f.prefix} ' : '';
      return f.type == FieldType.currency
          ? '$prefix${f.total!.toStringAsFixed(2)}'
          : '${f.total}';
    }
    if (f.trueCount != null) return '${f.trueCount}';
    if (f.tally != null && f.tally!.isNotEmpty) {
      return f.tally!.entries.map((e) => '${e.key}: ${e.value}').join(', ');
    }
    return '';
  }

  Widget _buildReportsList() {
    final filtered = _filteredReports;
    final missing = _missingChurches;

    if (filtered.isEmpty && missing.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inbox, size: 80, color: context.colors.emptyStateIcon),
              const SizedBox(height: 16),
              Text(
                _reports.isEmpty ? 'No submissions yet' : 'No reports found',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
              if (_reports.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Try adjusting your filters',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          if (index < filtered.length) {
            return _buildReportCard(filtered[index]);
          }
          return _buildMissingChurchesCard(missing);
        }, childCount: filtered.length + (missing.isNotEmpty ? 1 : 0)),
      ),
    );
  }

  Widget _buildReportCard(QuarterlyDepartmentReport report) {
    final isExpanded = _expandedCards.contains(report.id);
    final rows = displayRowsForReport(widget.template, report);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedCards.remove(report.id);
                } else {
                  _expandedCards.add(report.id);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          context.colors.primary,
                          context.colors.primaryContainer,
                        ],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.church,
                      color: context.colors.onPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.churchName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: context.colors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.person_outline,
                              size: 12,
                              color: context.colors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                report.submittedByName,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.colors.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildCompactChip(
                              'Submitted',
                              Icons.check_circle,
                              context.colors.primary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    color: context.colors.primary,
                    size: 28,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: context.colors.outline),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoRow(
                    Icons.access_time,
                    'Submitted',
                    DateFormat(
                      'MMM dd, yyyy • h:mm a',
                    ).format(report.submittedAt),
                    context.colors.primary,
                  ),
                  if (report.editedBy != null && report.updatedAt != null) ...[
                    const SizedBox(height: 8),
                    _buildInfoRow(
                      Icons.edit_outlined,
                      'Last updated',
                      DateFormat(
                        'MMM dd, yyyy • h:mm a',
                      ).format(report.updatedAt!),
                      context.colors.textSecondary,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.colors.withAlpha(
                        context.colors.primary,
                        0.05,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'All Fields',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: context.colors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final row in rows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    row.key,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: context.colors.textSecondary,
                                    ),
                                  ),
                                ),
                                Text(
                                  row.value,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: context.colors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMissingChurchesCard(List<Church> missing) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(
            'Churches without a submission (${missing.length})',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          leading: const Icon(Icons.error_outline, color: Colors.orange),
          children: [
            for (final church in missing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.church_outlined,
                      size: 16,
                      color: context.colors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        church.churchName,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactChip(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: context.colors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openPdfPreview() {
    final aggregate = _aggregate;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DepartmentReportPdfPreviewScreen(
          title: '${widget.template.name} Summary',
          fileName:
              '${widget.template.key}_summary_${widget.year}_Q${widget.quarter}.pdf',
          buildPdf: (_) =>
              DepartmentReportPdfService.instance.buildSummaryPdfBytes(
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

  /// Every field in [widget.template], in display order, with repeatingGroup
  /// entries expanded to one column per sub-field per repeat — using the
  /// template's own repeatCount so every row gets the same columns
  /// regardless of how many entries that particular report filled in.
  List<String> _canonicalFieldLabels() {
    final labels = <String>[];
    for (final field in widget.template.allFields) {
      if (field.type == FieldType.repeatingGroup) {
        final subFields = field.subFields ?? [];
        final repeatCount = field.repeatCount ?? 0;
        for (var i = 0; i < repeatCount; i++) {
          final repeatLabel =
              (field.repeatLabels != null && i < field.repeatLabels!.length)
              ? field.repeatLabels![i]
              : '${field.label} ${i + 1}';
          for (final sub in subFields) {
            labels.add('$repeatLabel — ${sub.label}');
          }
        }
      } else {
        labels.add(field.label);
      }
    }
    return labels;
  }

  Map<String, String> _rowValuesForReport(QuarterlyDepartmentReport report) {
    final map = <String, String>{};
    for (final field in widget.template.allFields) {
      final raw = report.values[field.id];
      if (field.type == FieldType.repeatingGroup) {
        final subFields = field.subFields ?? [];
        final repeatCount = field.repeatCount ?? 0;
        final list = raw is List ? raw : const [];
        for (var i = 0; i < repeatCount; i++) {
          final repeatLabel =
              (field.repeatLabels != null && i < field.repeatLabels!.length)
              ? field.repeatLabels![i]
              : '${field.label} ${i + 1}';
          final entry = i < list.length ? list[i] : null;
          for (final sub in subFields) {
            final label = '$repeatLabel — ${sub.label}';
            final value = entry is Map ? entry[sub.id] : null;
            map[label] = formatFieldValue(sub, value);
          }
        }
      } else {
        map[field.label] = formatFieldValue(field, raw);
      }
    }
    return map;
  }

  Future<void> _exportSummaryToExcel() async {
    setState(() => _isExporting = true);
    try {
      final aggregate = _aggregate;
      final excel = excel_pkg.Excel.createExcel();

      // Totals sheet — same breakdown shown in the Totals Breakdown card.
      final totalsSheet = excel['Totals'];
      final grouped = <String, List<FieldAggregate>>{};
      for (final f in aggregate.fields) {
        grouped.putIfAbsent(f.repeatLabel ?? '', () => []).add(f);
      }
      totalsSheet.appendRow([
        excel_pkg.TextCellValue(widget.template.name),
        excel_pkg.TextCellValue('Q${widget.quarter} ${widget.year}'),
      ]);
      totalsSheet.appendRow([
        excel_pkg.TextCellValue('Submitted'),
        excel_pkg.TextCellValue(
          '${aggregate.submittedCount} of ${aggregate.totalChurches} churches',
        ),
      ]);
      totalsSheet.appendRow([]);
      totalsSheet.appendRow([
        excel_pkg.TextCellValue('Field'),
        excel_pkg.TextCellValue('Total'),
      ]);
      for (final entry in grouped.entries) {
        if (entry.key.isNotEmpty) {
          totalsSheet.appendRow([excel_pkg.TextCellValue(entry.key)]);
        }
        for (final f in entry.value) {
          final value = _formatAggregateValue(f);
          if (value.isEmpty) continue;
          totalsSheet.appendRow([
            excel_pkg.TextCellValue(f.label),
            excel_pkg.TextCellValue(value),
          ]);
        }
      }

      // By Church sheet — every report, every field, flattened into columns.
      final churchSheet = excel['By Church'];
      final fieldLabels = _canonicalFieldLabels();
      final headers = [
        'Church',
        'Submitted By',
        'Submitted At',
        ...fieldLabels,
      ];
      churchSheet.appendRow(
        headers.map((h) => excel_pkg.TextCellValue(h)).toList(),
      );

      final dateFormat = DateFormat('yyyy-MM-dd HH:mm');
      for (final report in _reports) {
        final values = _rowValuesForReport(report);
        final row = [
          report.churchName,
          report.submittedByName,
          dateFormat.format(report.submittedAt),
          ...fieldLabels.map((label) => values[label] ?? ''),
        ];
        churchSheet.appendRow(
          row.map((v) => excel_pkg.TextCellValue(v)).toList(),
        );
      }

      for (final church in _missingChurches) {
        churchSheet.appendRow([
          excel_pkg.TextCellValue(church.churchName),
          excel_pkg.TextCellValue('— no submission —'),
          excel_pkg.TextCellValue(''),
          ...fieldLabels.map((_) => excel_pkg.TextCellValue('')),
        ]);
      }

      excel.delete('Sheet1');

      final bytes = excel.encode();
      if (bytes == null) {
        throw Exception('Failed to encode Excel file');
      }

      final directory = await getApplicationDocumentsDirectory();
      final fileName =
          '${widget.template.key}_summary_${widget.year}_Q${widget.quarter}.xlsx';
      final filePath = '${directory.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      await Share.shareXFiles(
        [XFile(filePath)],
        text: '${widget.template.name} Summary',
        subject: '${widget.template.name} Q${widget.quarter} ${widget.year}',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Excel file exported successfully'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }
}
