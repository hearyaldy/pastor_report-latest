import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
// lib/screens/all_pastor_reports_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/activity_model.dart';
import 'package:pastor_report/models/district_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/screens/pastor_report_detail_screen.dart';
import 'package:pastor_report/services/activity_storage_service.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/settings_service.dart';
import 'package:pastor_report/services/user_management_service.dart';
import 'package:pastor_report/utils/theme_colors.dart';

/// Mission-wide, read-only browser for every pastor's activity report
/// submitted to the current user's mission — the mission leadership
/// counterpart to [AllBorangBReportsScreen], styled the same way. Only
/// activities created after the `missionId` field was added will appear
/// here; older entries have no mission to scope by.
class AllPastorReportsScreen extends StatefulWidget {
  const AllPastorReportsScreen({super.key});

  @override
  State<AllPastorReportsScreen> createState() => _AllPastorReportsScreenState();
}

class _AllPastorReportsScreenState extends State<AllPastorReportsScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<Activity> _reports = [];
  List<District> _districts = [];
  List<Mission> _missions = [];
  // Resolved uid -> displayName, for reports whose stored userName snapshot
  // is missing (older data, pre-dating that field). Keeps "connected to a
  // pastor" even when the report itself has no readable name saved on it.
  Map<String, String> _pastorNames = {};
  // Mileage reimbursement rate — same local setting pastors use on their own
  // Activities screen — so Cost shows consistently alongside Mileage here.
  double _kmCost = 0.50;
  bool _isLoading = true;
  String? _loadError;
  String _searchQuery = '';
  String _sortBy = 'Date (Newest)';
  bool _isSortExpanded = false;
  String?
  _missionFilter; // Admin/Super Admin only — scopes the server query itself
  String? _districtFilter;
  String?
  _churchFilter; // matches Activity.location — the only per-report "place" field
  int? _yearFilter;
  DateTime? _monthFilter; // first-of-month; filters by year+month

  bool get _isAdmin => context.read<AuthProvider>().user?.isAdmin ?? false;

  // Districts with at least one report, keyed by id. A report's districtId
  // is only populated going forward (see getActivitiesByMission), so older
  // entries won't resolve to a name and are left out of this list.
  List<District> get _districtsWithReports {
    final ids = _reports.map((r) => r.districtId).whereType<String>().toSet();
    return _districts.where((d) => ids.contains(d.id)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  List<String> get _availableChurches {
    final locations = _reports
        .map((r) => r.location ?? '')
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList();
    locations.sort();
    return locations;
  }

  List<DateTime> get _availableMonths {
    final months = _reports
        .map((r) => DateTime(r.date.year, r.date.month))
        .toSet()
        .toList();
    months.sort((a, b) => b.compareTo(a));
    return months;
  }

  List<int> get _availableYears {
    final years = _reports.map((r) => r.date.year).toSet().toList();
    years.sort((a, b) => b.compareTo(a));
    return years;
  }

  String _districtName(String? districtId) {
    if (districtId == null) return '';
    final match = _districts.where((d) => d.id == districtId);
    return match.isNotEmpty ? match.first.name : districtId;
  }

  String _missionName(String? missionId) {
    if (missionId == null) return '';
    final match = _missions.where((m) => m.id == missionId);
    return match.isNotEmpty ? match.first.name : missionId;
  }

  /// The report's stored name snapshot if it has one, else the pastor's
  /// current name resolved from their user doc, else the "Unknown pastor"
  /// fallback for reports with no name and no resolvable user record.
  String _pastorName(Activity report) {
    if (report.userName != null && report.userName!.isNotEmpty)
      return report.userName!;
    final resolved = _pastorNames[report.userId];
    if (resolved != null && resolved.isNotEmpty) return resolved;
    return 'Unknown pastor';
  }

  List<Activity> get _filteredReports {
    var filtered = List<Activity>.from(_reports);

    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered.where((r) {
        final name = _pastorName(r).toLowerCase();
        final activities = r.activities.toLowerCase();
        final location = (r.location ?? '').toLowerCase();
        return name.contains(query) ||
            activities.contains(query) ||
            location.contains(query);
      }).toList();
    }

    if (_districtFilter != null) {
      filtered = filtered
          .where((r) => r.districtId == _districtFilter)
          .toList();
    }
    if (_churchFilter != null) {
      filtered = filtered.where((r) => r.location == _churchFilter).toList();
    }
    if (_yearFilter != null) {
      filtered = filtered.where((r) => r.date.year == _yearFilter).toList();
    }
    if (_monthFilter != null) {
      filtered = filtered
          .where(
            (r) =>
                r.date.year == _monthFilter!.year &&
                r.date.month == _monthFilter!.month,
          )
          .toList();
    }

    switch (_sortBy) {
      case 'Date (Newest)':
        filtered.sort((a, b) => b.date.compareTo(a.date));
        break;
      case 'Date (Oldest)':
        filtered.sort((a, b) => a.date.compareTo(b.date));
        break;
      case 'Pastor (A-Z)':
        filtered.sort((a, b) => _pastorName(a).compareTo(_pastorName(b)));
        break;
      case 'Mileage (Highest)':
        filtered.sort((a, b) => b.mileage.compareTo(a.mileage));
        break;
    }

    return filtered;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadKmCost();
  }

  Future<void> _loadKmCost() async {
    final cost = await SettingsService.instance.getKmCost();
    if (!mounted) return;
    setState(() => _kmCost = cost);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final isAdmin = _isAdmin;
      final missionId = context.read<AuthProvider>().user?.mission;

      if (!isAdmin && (missionId == null || missionId.isEmpty)) {
        setState(() {
          _reports = [];
          _isLoading = false;
        });
        return;
      }

      List<Activity> reports;
      if (isAdmin) {
        // Admin/Super Admin aren't scoped to one mission — they can browse
        // every mission's reports, or narrow to one via the Mission filter.
        final scope = _missionFilter;
        final results = await Future.wait([
          scope != null
              ? ActivityStorageService.instance.getActivitiesByMission(scope)
              : ActivityStorageService.instance.getAllActivities(),
          MissionService().getAllMissions(),
          scope != null
              ? DistrictService.instance.getDistrictsByMission(scope)
              : DistrictService.instance.getAllDistricts(),
        ]);
        reports = results[0] as List<Activity>;
        _missions = results[1] as List<Mission>;
        _districts = results[2] as List<District>;
      } else {
        final results = await Future.wait([
          ActivityStorageService.instance.getActivitiesByMission(missionId!),
          DistrictService.instance.getDistrictsByMission(missionId),
        ]);
        reports = results[0] as List<Activity>;
        _districts = results[1] as List<District>;
      }

      // Connect reports with no stored name snapshot (older data, from
      // before the userName field existed) back to their pastor, by
      // resolving the missing names from their user docs.
      final missingIds = reports
          .where(
            (r) =>
                (r.userName == null || r.userName!.isEmpty) && r.userId != null,
          )
          .map((r) => r.userId!)
          .toSet()
          .toList();
      var pastorNames = <String, String>{};
      if (missingIds.isNotEmpty) {
        try {
          final users = isAdmin
              ? await UserManagementService().getUsersByIds(missingIds)
              : await UserManagementService().getUsersByMission(missionId!);
          pastorNames = {for (final u in users) u.uid: u.displayName};
        } catch (_) {
          // Non-fatal — those reports just keep the "Unknown pastor" fallback.
        }
      }

      if (!mounted) return;
      setState(() {
        _reports = reports;
        _pastorNames = pastorNames;
        _isLoading = false;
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
                            _buildTopFilters(),
                            const SizedBox(height: 16),
                            _buildActiveFiltersChips(),
                          ],
                        ),
                      ),
                    ),
                    _buildReportsList(),
                  ],
                ],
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
              padding: const EdgeInsets.fromLTRB(56, 20, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Pastor Reports',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: context.colors.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Activity reports submitted across this mission',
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
    final filtered = _filteredReports;
    final totalMileage = filtered.fold<double>(0, (sum, r) => sum + r.mileage);
    final uniquePastors = filtered
        .map((r) => r.userId ?? _pastorName(r))
        .where((n) => n.isNotEmpty)
        .toSet()
        .length;

    return Column(
      children: [
        ResponsiveCardGrid(
          minCardWidth: 130,
          maxColumns: 2,
          children: [
            _buildStatCard(
              'Reports',
              '${filtered.length}',
              Icons.description,
              context.colors.primary,
            ),
            _buildStatCard(
              'Pastors',
              '$uniquePastors',
              Icons.people,
              Colors.blue,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'Total Mileage',
                '${totalMileage.toStringAsFixed(0)} km',
                Icons.directions_car,
                Colors.teal,
              ),
            ),
          ],
        ),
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

  Widget _buildTopFilters() {
    final showMission = _isAdmin && _missions.isNotEmpty;

    final rows = <Widget>[];
    if (_districtsWithReports.isNotEmpty)
      rows.add(Expanded(child: _buildDistrictFilter()));
    if (_availableChurches.isNotEmpty) {
      if (rows.isNotEmpty) rows.add(const SizedBox(width: 12));
      rows.add(Expanded(child: _buildChurchFilter()));
    }

    final rows2 = <Widget>[];
    if (_availableYears.isNotEmpty)
      rows2.add(Expanded(child: _buildYearFilter()));
    if (_availableMonths.isNotEmpty) {
      if (rows2.isNotEmpty) rows2.add(const SizedBox(width: 12));
      rows2.add(Expanded(child: _buildMonthFilter()));
    }

    if (!showMission && rows.isEmpty && rows2.isEmpty)
      return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.tune, size: 16, color: context.colors.textSecondary),
            const SizedBox(width: 6),
            Text(
              'Filter By',
              style: TextStyle(
                fontSize: 12,
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (showMission) _buildMissionFilter(),
        if (showMission && (rows.isNotEmpty || rows2.isNotEmpty))
          const SizedBox(height: 12),
        if (rows.isNotEmpty) Row(children: rows),
        if (rows.isNotEmpty && rows2.isNotEmpty) const SizedBox(height: 12),
        if (rows2.isNotEmpty) Row(children: rows2),
      ],
    );
  }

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

    if (_missionFilter != null) {
      activeFilters.add(
        _buildFilterChip('Mission: ${_missionName(_missionFilter)}', () {
          setState(() {
            _missionFilter = null;
            _districtFilter = null;
            _churchFilter = null;
            _yearFilter = null;
            _monthFilter = null;
          });
          _load();
        }),
      );
    }
    if (_districtFilter != null) {
      activeFilters.add(
        _buildFilterChip('District: ${_districtName(_districtFilter)}', () {
          setState(() => _districtFilter = null);
        }),
      );
    }
    if (_churchFilter != null) {
      activeFilters.add(
        _buildFilterChip('Church: $_churchFilter', () {
          setState(() => _churchFilter = null);
        }),
      );
    }
    if (_yearFilter != null) {
      activeFilters.add(
        _buildFilterChip('Year: $_yearFilter', () {
          setState(() => _yearFilter = null);
        }),
      );
    }
    if (_monthFilter != null) {
      activeFilters.add(
        _buildFilterChip(
          'Month: ${DateFormat('MMM yyyy').format(_monthFilter!)}',
          () {
            setState(() => _monthFilter = null);
          },
        ),
      );
    }
    if (_sortBy != 'Date (Newest)') {
      activeFilters.add(
        _buildFilterChip('Sort: $_sortBy', () {
          setState(() => _sortBy = 'Date (Newest)');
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
                final missionChanged = _missionFilter != null;
                setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                  _missionFilter = null;
                  _districtFilter = null;
                  _churchFilter = null;
                  _yearFilter = null;
                  _monthFilter = null;
                  _sortBy = 'Date (Newest)';
                });
                if (missionChanged) _load();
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
        _searchQuery.isNotEmpty ||
        _sortBy != 'Date (Newest)' ||
        _missionFilter != null ||
        _districtFilter != null ||
        _churchFilter != null ||
        _yearFilter != null ||
        _monthFilter != null;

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
        hintText: 'Search by pastor, activity, or location...',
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

  Widget _buildMissionFilter() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _missionFilter,
          hint: const Text('All Missions'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Missions')),
            ..._missions.map(
              (m) => DropdownMenuItem(value: m.id, child: Text(m.name)),
            ),
          ],
          onChanged: (value) {
            setState(() {
              _missionFilter = value;
              _districtFilter = null;
              _churchFilter = null;
              _yearFilter = null;
              _monthFilter = null;
            });
            _load();
          },
        ),
      ),
    );
  }

  Widget _buildDistrictFilter() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _districtFilter,
          hint: const Text('All Districts'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Districts')),
            ..._districtsWithReports.map(
              (d) => DropdownMenuItem(value: d.id, child: Text(d.name)),
            ),
          ],
          onChanged: (value) => setState(() => _districtFilter = value),
        ),
      ),
    );
  }

  Widget _buildChurchFilter() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _churchFilter,
          hint: const Text('All Churches'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Churches')),
            ..._availableChurches.map(
              (c) => DropdownMenuItem(value: c, child: Text(c)),
            ),
          ],
          onChanged: (value) => setState(() => _churchFilter = value),
        ),
      ),
    );
  }

  Widget _buildYearFilter() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: _yearFilter,
          hint: const Text('All Years'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Years')),
            ..._availableYears.map(
              (y) => DropdownMenuItem(value: y, child: Text('$y')),
            ),
          ],
          onChanged: (value) => setState(() => _yearFilter = value),
        ),
      ),
    );
  }

  Widget _buildMonthFilter() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<DateTime?>(
          value: _monthFilter,
          hint: const Text('All Months'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Months')),
            ..._availableMonths.map(
              (m) => DropdownMenuItem(
                value: m,
                child: Text(DateFormat('MMM yyyy').format(m)),
              ),
            ),
          ],
          onChanged: (value) => setState(() => _monthFilter = value),
        ),
      ),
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
                    value: 'Date (Newest)',
                    child: Text('Date (Newest First)'),
                  ),
                  DropdownMenuItem(
                    value: 'Date (Oldest)',
                    child: Text('Date (Oldest First)'),
                  ),
                  DropdownMenuItem(
                    value: 'Pastor (A-Z)',
                    child: Text('Pastor (A-Z)'),
                  ),
                  DropdownMenuItem(
                    value: 'Mileage (Highest)',
                    child: Text('Mileage (Highest)'),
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

  Widget _buildReportsList() {
    final filtered = _filteredReports;

    if (filtered.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inbox, size: 80, color: context.colors.emptyStateIcon),
              const SizedBox(height: 16),
              Text(
                _reports.isEmpty
                    ? 'No activity reports yet'
                    : 'No reports found',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _reports.isEmpty
                    ? 'Reports submitted by pastors in this mission will appear here.'
                    : 'Try adjusting your filters',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _buildReportCard(filtered[index]),
          childCount: filtered.length,
        ),
      ),
    );
  }

  Widget _buildReportCard(Activity report) {
    final dateStr = DateFormat('MMM dd, yyyy').format(report.date);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PastorReportDetailScreen(
                report: report,
                pastorName: _pastorName(report),
                districtName: report.districtId != null
                    ? _districtName(report.districtId)
                    : null,
                missionName: _isAdmin && report.missionId != null
                    ? _missionName(report.missionId)
                    : null,
                kmCost: _kmCost,
              ),
            ),
          );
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
                  Icons.person,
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
                      _pastorName(report),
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
                          Icons.calendar_month,
                          size: 12,
                          color: context.colors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          dateStr,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.textSecondary,
                          ),
                        ),
                        if (report.mileage > 0) ...[
                          const SizedBox(width: 8),
                          _buildCompactChip(
                            '${report.mileage.toStringAsFixed(0)} km',
                            Icons.directions_car,
                            Colors.teal,
                          ),
                          const SizedBox(width: 8),
                          _buildCompactChip(
                            'RM${report.calculateCost(_kmCost).toStringAsFixed(2)}',
                            Icons.attach_money,
                            Colors.green,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      report.activities,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.colors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                color: context.colors.primary,
                size: 28,
              ),
            ],
          ),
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
}
