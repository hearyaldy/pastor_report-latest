import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
import 'package:pastor_report/utils/collection_totals.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pastor_report/models/financial_report_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/district_model.dart';
import 'package:pastor_report/models/region_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/services/financial_report_service.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/region_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/user_management_service.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pastor_report/screens/financial_report_edit_screen.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:excel/excel.dart' as excel;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pastor_report/screens/admin/financial_reports_all_tab.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class FinancialReportsScreen extends StatefulWidget {
  const FinancialReportsScreen({super.key});

  @override
  State<FinancialReportsScreen> createState() => _FinancialReportsScreenState();
}

class _FinancialReportsScreenState extends State<FinancialReportsScreen>
    with SingleTickerProviderStateMixin {
  final FinancialReportService _reportService = FinancialReportService();
  final ChurchService _churchService = ChurchService();
  final DistrictService _districtService = DistrictService();
  final RegionService _regionService = RegionService();
  final MissionService _missionService = MissionService();
  final UserManagementService _userService = UserManagementService();

  TabController? _tabController;

  List<FinancialReport> _reports = [];
  int _collectionReviewCount = 0;
  List<Church> _churches = [];
  List<District> _districts = [];
  List<Region> _regions = [];
  List<Mission> _missions = [];

  // Cache for user names to avoid repeated lookups
  final Map<String, String> _userNameCache = {};

  DateTime _selectedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );
  String? _selectedMissionId;
  String? _selectedRegionId;
  String? _selectedDistrictId;
  String? _selectedChurchId;
  bool _isLoading = true;
  bool _isExporting = false;
  final Set<String> _expandedReportIds = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;

      // OPTIMIZED: Load data in parallel instead of sequentially
      if (user?.userRole == UserRole.districtPastor) {
        // District pastors only see their district - parallel loading
        final futures = await Future.wait([
          _missionService.getAllMissions(),
          _regionService.getAllRegions(),
          user?.district != null
              ? _districtService.getDistrictById(user!.district!)
              : Future.value(null),
          user?.district != null
              ? _churchService.getChurchesByDistrict(user!.district!)
              : Future.value(<Church>[]),
        ]);

        _missions = futures[0] as List<Mission>;
        _regions = futures[1] as List<Region>;
        _districts = futures[2] != null ? [futures[2] as District] : [];
        _churches = futures[3] as List<Church>;
      } else if (user?.userRole == UserRole.churchTreasurer) {
        // Church treasurers only see their church - parallel loading
        final futures = await Future.wait([
          _missionService.getAllMissions(),
          _regionService.getAllRegions(),
          _districtService.getAllDistricts(),
          user?.churchId != null
              ? _churchService.getChurchById(user!.churchId!)
              : Future.value(null),
        ]);

        _missions = futures[0] as List<Mission>;
        _regions = futures[1] as List<Region>;
        _districts = futures[2] as List<District>;
        _churches = futures[3] != null ? [futures[3] as Church] : [];
      } else if (user?.isAdmin == false &&
          user?.mission != null &&
          user!.mission!.isNotEmpty) {
        // Mission-scoped roles (missionAdmin, ministerialSecretary, officer, director)
        // load only their own mission's data.
        _selectedMissionId ??= user.mission;
        final futures = await Future.wait([
          _missionService.getAllMissions(),
          _regionService.getRegionsByMission(user.mission!),
          _districtService.getDistrictsByMission(user.mission!),
          _churchService.getChurchesByMission(user.mission!),
        ]);

        _missions = futures[0] as List<Mission>;
        _regions = futures[1] as List<Region>;
        _districts = futures[2] as List<District>;
        _churches = futures[3] as List<Church>;
      } else {
        // Admins and super admins see everything - parallel loading
        final futures = await Future.wait([
          _missionService.getAllMissions(),
          _regionService.getAllRegions(),
          _districtService.getAllDistricts(),
          _churchService.getAllChurches(),
        ]);

        _missions = futures[0] as List<Mission>;
        _regions = futures[1] as List<Region>;
        _districts = futures[2] as List<District>;
        _churches = futures[3] as List<Church>;
      }

      // Sort regions naturally (1, 2, 3... not 1, 10, 2, 3)
      _regions.sort(_naturalSort);

      // Fetch within the account's scope, choose one church/month record,
      // validate assignments, then apply the visible filters.
      if (user?.userRole == UserRole.districtPastor ||
          user?.userRole == UserRole.churchTreasurer) {
        final copies = await Future.wait(
          _churches.map(
            (church) => _reportService.getReportsByChurch(church.id),
          ),
        );
        _reports = copies.expand((items) => items).toList();
      } else {
        _reports = await _reportService.getReportsByMonth(
          _selectedMonth,
          missionId: _selectedMissionId,
        );
      }
      final selected = selectCollectionReports(_reports);
      final prepared = <FinancialReport>[];
      final reviewIssues = <String>{};
      for (final mission in _missions.where(
        (mission) =>
            _selectedMissionId == null || mission.id == _selectedMissionId,
      )) {
        final districtIds = _districts
            .where((district) => district.missionId == mission.id)
            .map((district) => district.id)
            .toSet();
        final missionChurches = _churches
            .where(
              (church) =>
                  church.missionId == mission.id ||
                  (church.missionId == null &&
                      districtIds.contains(church.districtId)),
            )
            .toList();
        final selection = prepareCollectionReports(
          selected,
          missionChurches,
          _districts
              .where((district) => districtIds.contains(district.id))
              .toList(),
          [mission.id, mission.name],
        );
        prepared.addAll(selection.reports);
        reviewIssues.addAll(selection.issues);
      }
      _collectionReviewCount = reviewIssues.length;
      _reports = prepared
          .where(
            (report) =>
                report.month.year == _selectedMonth.year &&
                report.month.month == _selectedMonth.month &&
                (_selectedDistrictId == null ||
                    report.districtId == _selectedDistrictId) &&
                (_selectedChurchId == null ||
                    report.churchId == _selectedChurchId) &&
                (_selectedRegionId == null ||
                    report.regionId == _selectedRegionId),
          )
          .toList();
      _reports.sort((a, b) => b.totalFinancial.compareTo(a.totalFinancial));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error loading data: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _getChurchName(String? churchId) {
    if (churchId == null) return 'Unknown';
    final church = _churches.firstWhere(
      (c) => c.id == churchId,
      orElse: () => Church(
        id: '',
        userId: '',
        churchName: 'Unknown',
        elderName: '',
        status: ChurchStatus.organizedChurch,
        elderEmail: '',
        elderPhone: '',
        createdAt: DateTime.now(),
      ),
    );
    return church.churchName;
  }

  String _getDistrictName(String? districtId) {
    if (districtId == null) return 'N/A';
    final district = _districts.firstWhere(
      (d) => d.id == districtId,
      orElse: () => District(
        id: '',
        name: 'Unknown',
        code: '',
        regionId: '',
        missionId: '',
        createdBy: '',
        createdAt: DateTime.now(),
      ),
    );
    return district.name;
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
        1,
      );
    });
    _loadData();
  }

  // Check if user has permission to access financial reports
  bool _hasAccess(UserModel? user) {
    if (user == null) return false;

    return user.isAdmin ||
        user.isMissionAdmin ||
        user.userRole == UserRole.churchTreasurer ||
        user.userRole == UserRole.districtPastor;
  }

  // Check if user can edit or delete reports
  bool _canEditReport(UserModel? user, FinancialReport report) {
    if (user == null) return false;

    // Admins and super admins can edit any report
    if (user.userRole == UserRole.admin ||
        user.userRole == UserRole.superAdmin) {
      return true;
    }

    // District pastors can edit reports in their district
    if (user.userRole == UserRole.districtPastor) {
      return report.districtId == user.district;
    }

    // Church treasurers can edit their own church reports
    if (user.userRole == UserRole.churchTreasurer &&
        user.canAccessFinancialReports) {
      return report.churchId == user.churchId;
    }

    return false;
  }

  // Check if user can add new reports
  bool _canAddReport(UserModel? user) {
    if (user == null) return false;

    return user.userRole == UserRole.admin ||
        user.userRole == UserRole.superAdmin ||
        user.userRole == UserRole.districtPastor ||
        user.userRole == UserRole.churchTreasurer;
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.user;

    // Check access permission
    if (!_hasAccess(user)) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock, size: 72, color: Theme.of(context).dividerColor),
              const SizedBox(height: 16),
              Text(
                'Access Denied',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You do not have permission to view financial reports',
                style: TextStyle(
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Check if tab controller is initialized
    if (_tabController == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final totals = collectionTotals(_reports);
    final totalTithe = totals['tithe']!;
    final totalOfferings = totals['offerings']!;
    final totalSpecial = totals['specialOfferings']! + totals['custom']!;
    final grandTotal = totals['total']!;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      floatingActionButton: _canAddReport(user)
          ? FloatingActionButton.extended(
              onPressed: () => _showAddReportDialog(user),
              backgroundColor: AppColors.primaryLight,
              icon: const Icon(Icons.add),
              label: const Text('Add Report'),
            )
          : null,
      body: WebWrapper(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverAppBar(
                expandedHeight: 160,
                pinned: true,
                elevation: 0,
                backgroundColor: AppColors.primaryLight,
                foregroundColor: Colors.white,
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.primaryLight,
                          AppColors.primaryLight.withValues(alpha: 0.9),
                          AppColors.primaryDark,
                        ],
                      ),
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 60),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.assessment,
                                    size: 28,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Financial Reports',
                                        style: TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).cardColor,
                                        ),
                                      ),
                                      Text(
                                        'Tithe & offerings analytics',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(56),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TabBar(
                        controller: _tabController!,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        labelColor: AppColors.primaryLight,
                        unselectedLabelColor: Colors.white,
                        labelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        tabs: const [
                          Tab(
                            icon: Icon(Icons.dashboard, size: 18),
                            text: 'Dashboard',
                            height: 48,
                          ),
                          Tab(
                            icon: Icon(Icons.list_alt, size: 18),
                            text: 'All Reports',
                            height: 48,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                actions: [
                  // Export button with loading state
                  _isExporting
                      ? Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).cardColor,
                            ),
                          ),
                        )
                      : IconButton(
                          icon: const Icon(Icons.download),
                          tooltip: 'Export Reports',
                          onPressed: _reports.isEmpty
                              ? null
                              : _showExportConfirmation,
                        ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                    onPressed: _loadData,
                  ),
                ],
              ),
            ];
          },
          body: TabBarView(
            controller: _tabController!,
            children: [
              // Dashboard Tab (existing content)
              RefreshIndicator(
                onRefresh: _loadData,
                child: CustomScrollView(
                  slivers: [
                    _buildMonthSelector(),
                    _buildFilters(),
                    if (_collectionReviewCount > 0)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Assignment review required: $_collectionReviewCount report(s) excluded.',
                          ),
                        ),
                      ),
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Approved reports take priority, then submitted, then drafts. Draft-only amounts are provisional.',
                        ),
                      ),
                    ),
                    _buildFinancialSummary(
                      totalTithe,
                      totalOfferings,
                      totalSpecial,
                      grandTotal,
                    ),
                    _buildReportsList(),
                    const SliverToBoxAdapter(child: SizedBox(height: 100)),
                  ],
                ),
              ),
              // All Reports Tab
              FinancialReportsAllTab(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthSelector() {
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
              style: IconButton.styleFrom(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
            Expanded(
              child: Center(
                child: Column(
                  children: [
                    Text(
                      DateFormat('MMMM yyyy').format(_selectedMonth),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${_reports.length} reports',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right),
              style: IconButton.styleFrom(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    final isDistrictPastor = user?.userRole == UserRole.districtPastor;
    // Mission-level leadership (missionAdmin, ministerialSecretary, officer,
    // director) is locked to their own mission — same scoping as _loadData's
    // "mission-scoped roles" branch — so they must not get a Mission
    // dropdown listing every mission in the app.
    final isMissionScoped =
        !isDistrictPastor &&
        user?.userRole != UserRole.churchTreasurer &&
        user?.isAdmin == false &&
        user?.mission != null &&
        user!.mission!.isNotEmpty;

    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // District pastors: show a fixed district label — no Mission/Region/District dropdowns
            if (isDistrictPastor) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_city,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Chip(
                      label: Text(
                        _districts.isNotEmpty
                            ? _districts
                                  .firstWhere(
                                    (d) => d.id == _selectedDistrictId,
                                    orElse: () => _districts.first,
                                  )
                                  .name
                            : (user?.district ?? 'My District'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.1),
                      side: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Mission-level leadership: fixed mission label — no dropdown,
              // so they can't browse into other missions' data.
              if (isMissionScoped) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.business,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text(
                          _missionService.getMissionNameById(user.mission),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.1),
                        side: BorderSide(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.3),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                // Mission selector — Admin/Super Admin only
                _buildFilterDropdown(
                  'Mission',
                  _selectedMissionId,
                  [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All Missions'),
                    ),
                    ..._missions.map(
                      (m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(m.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  (value) {
                    setState(() {
                      _selectedMissionId = value;
                      _selectedRegionId = null;
                      _selectedDistrictId = null;
                      _selectedChurchId = null;
                    });
                    _loadData();
                  },
                  Icons.business,
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildFilterDropdown(
                      'Region',
                      _selectedRegionId,
                      [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All Regions'),
                        ),
                        ..._regions
                            .where(
                              (r) =>
                                  _selectedMissionId == null ||
                                  r.missionId == _selectedMissionId,
                            )
                            .map(
                              (r) => DropdownMenuItem(
                                value: r.id,
                                child: Text(
                                  r.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                      ],
                      (value) {
                        setState(() {
                          _selectedRegionId = value;
                          _selectedDistrictId = null;
                          _selectedChurchId = null;
                        });
                        _loadData();
                      },
                      Icons.map,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildFilterDropdown(
                      'District',
                      _selectedDistrictId,
                      [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All Districts'),
                        ),
                        ..._districts
                            .where(
                              (d) =>
                                  _selectedRegionId == null ||
                                  d.regionId == _selectedRegionId,
                            )
                            .map(
                              (d) => DropdownMenuItem(
                                value: d.id,
                                child: Text(
                                  d.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                      ],
                      (value) {
                        setState(() {
                          _selectedDistrictId = value;
                          _selectedChurchId = null;
                        });
                        _loadData();
                      },
                      Icons.location_city,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            // Church filter — available for all roles
            _buildFilterDropdown(
              'Church',
              _selectedChurchId,
              [
                const DropdownMenuItem(
                  value: null,
                  child: Text('All Churches'),
                ),
                ..._churches
                    .where(
                      (c) =>
                          (_selectedDistrictId == null ||
                              c.districtId == _selectedDistrictId) &&
                          (_selectedRegionId == null ||
                              c.regionId == _selectedRegionId),
                    )
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(
                          c.churchName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
              ],
              (value) {
                setState(() => _selectedChurchId = value);
                _loadData();
              },
              Icons.church,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterDropdown(
    String label,
    String? value,
    List<DropdownMenuItem<String?>> items,
    ValueChanged<String?> onChanged,
    IconData icon,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 20, color: AppColors.primaryLight),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildFinancialSummary(
    double tithe,
    double offerings,
    double special,
    double total,
  ) {
    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Grand Total Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primaryLight, AppColors.primaryDark],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryLight.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  const Text(
                    'Total Collection',
                    style: TextStyle(fontSize: 16, color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'RM ${total.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).cardColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Breakdown Cards
            ResponsiveCardGrid(
              minCardWidth: 210,
              maxColumns: 3,
              children: [
                _buildBreakdownCard(
                  'Tithe',
                  tithe,
                  Icons.account_balance,
                  Colors.blue,
                  total > 0 ? (tithe / total * 100) : 0,
                ),
                _buildBreakdownCard(
                  'Offerings',
                  offerings,
                  Icons.volunteer_activism,
                  Colors.green,
                  total > 0 ? (offerings / total * 100) : 0,
                ),
                _buildBreakdownCard(
                  'Special & Custom',
                  special,
                  Icons.card_giftcard,
                  Colors.orange,
                  total > 0 ? (special / total * 100) : 0,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBreakdownCard(
    String title,
    double amount,
    IconData icon,
    Color color,
    double percentage,
  ) => StatisticCard(
    label: title,
    value: 'RM ${amount.toStringAsFixed(0)}',
    icon: icon,
    accent: color,
    valueFontSize: 22,
    supportingText: '${percentage.toStringAsFixed(0)}% of collection',
  );

  Widget _buildReportsList() {
    if (_isLoading) {
      return const SliverFillRemaining(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_reports.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.assessment_outlined,
                size: 64,
                color: Theme.of(context).dividerColor,
              ),
              const SizedBox(height: 16),
              Text(
                'No reports found',
                style: TextStyle(
                  fontSize: 18,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'No financial reports for ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
                style: TextStyle(
                  color: Theme.of(
                    context,
                  ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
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
        delegate: SliverChildBuilderDelegate((context, index) {
          final report = _reports[index];
          return _buildReportCard(report, index + 1);
        }, childCount: _reports.length),
      ),
    );
  }

  Widget _buildReportCard(FinancialReport report, int rank) {
    final churchName = _getChurchName(report.churchId);
    final districtName = _getDistrictName(report.districtId);
    // Add state for expansion
    final isExpanded = _expandedReportIds.contains(report.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Main card with expand/collapse functionality
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedReportIds.remove(report.id);
                  } else {
                    _expandedReportIds.add(report.id);
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // Rank Badge
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: rank <= 3
                            ? (rank == 1
                                  ? Colors.amber
                                  : rank == 2
                                  ? Colors.grey[400]
                                  : Colors.brown[300])
                            : Colors.grey[200],
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          '#$rank',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: rank <= 3 ? Colors.white : Colors.grey[700],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            churchName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.location_city,
                                size: 14,
                                color: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.color,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                districtName,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.color,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'RM ${report.totalFinancial.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryLight,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _getStatusColor(
                              report.status,
                            ).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            report.status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _getStatusColor(report.status),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Icon(
                          isExpanded ? Icons.expand_less : Icons.expand_more,
                          color: Colors.grey,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Expanded content - only shown when expanded
          if (isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ResponsiveCardGrid(
                    minCardWidth: 210,
                    maxColumns: 3,
                    children: [
                      _buildMiniStat('Tithe', report.tithe, Colors.blue),
                      _buildMiniStat(
                        'Offerings',
                        report.offerings,
                        Colors.green,
                      ),
                      _buildMiniStat(
                        'Special',
                        report.specialOfferings,
                        Colors.orange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Submitted by info
                  Row(
                    children: [
                      Icon(
                        Icons.person,
                        size: 12,
                        color: Theme.of(
                          context,
                        ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FutureBuilder<String>(
                          future: _getUserName(report.submittedBy),
                          builder: (context, snapshot) {
                            final userName = snapshot.data ?? 'Loading...';
                            return Text(
                              'Submitted by $userName',
                              style: TextStyle(
                                fontSize: 10,
                                color: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.color,
                              ),
                              overflow: TextOverflow.ellipsis,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // Last edit info
                  if (report.history.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.history,
                          size: 12,
                          color: Theme.of(
                            context,
                          ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            report.history.last.action == 'created'
                                ? 'Created: ${DateFormat('dd MMM, HH:mm').format(report.history.last.editedAt)}'
                                : 'Edited: ${DateFormat('dd MMM, HH:mm').format(report.history.last.editedAt)}',
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(
                                context,
                              ).textTheme.bodySmall?.color,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  // Full edit history section (if more than 1 entry)
                  if (report.history.length > 1) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.timeline,
                                size: 14,
                                color: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.color,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Edit History (${report.history.length} entries)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(
                                    context,
                                  ).textTheme.bodyMedium?.color,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...report.history.reversed.take(3).map((entry) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.only(
                                      top: 5,
                                      right: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: entry.action == 'created'
                                          ? Colors.green
                                          : entry.action == 'approved'
                                          ? Colors.blue
                                          : Colors.orange,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${entry.action == 'created'
                                              ? '✨ Created'
                                              : entry.action == 'approved'
                                              ? '✓ Approved'
                                              : '✏️ Updated'} by ${entry.editorName}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurface,
                                          ),
                                        ),
                                        Text(
                                          DateFormat(
                                            'dd MMM yyyy, HH:mm',
                                          ).format(entry.editedAt),
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: Theme.of(
                                              context,
                                            ).textTheme.bodySmall?.color,
                                          ),
                                        ),
                                        if (entry.changes != null &&
                                            entry.changes!.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            'Changed: ${entry.changes!.keys.join(", ")}',
                                            style: TextStyle(
                                              fontSize: 9,
                                              color: Theme.of(
                                                context,
                                              ).textTheme.bodySmall?.color,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                          if (report.history.length > 3) ...[
                            const SizedBox(height: 4),
                            Text(
                              '+ ${report.history.length - 3} more edits',
                              style: TextStyle(
                                fontSize: 9,
                                color: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.color,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, double amount, Color color) =>
      StatisticCard(
        label: label,
        value: 'RM ${amount.toStringAsFixed(0)}',
        icon: Icons.account_balance_wallet_outlined,
        accent: color,
        valueFontSize: 18,
        compact: true,
      );

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'submitted':
        return Colors.blue;
      case 'draft':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  // Export report to Excel
  Future<void> _exportToExcel(FinancialReport report) async {
    try {
      final churchName = _getChurchName(report.churchId);

      // In a real implementation, you would create Excel file here
      // using the Excel package with proper type handling

      // For now, show a sample implementation message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Excel export feature will be implemented with proper Excel package',
            ),
          ),
        );

        // To simulate sharing
        await Share.share(
          'Financial Report for $churchName - ${DateFormat('MMMM yyyy').format(report.month)}\n'
          'Tithe: RM ${report.tithe.toStringAsFixed(2)}\n'
          'Offerings: RM ${report.offerings.toStringAsFixed(2)}\n'
          'Special: RM ${report.specialOfferings.toStringAsFixed(2)}\n'
          'Total: RM ${report.totalFinancial.toStringAsFixed(2)}',
          subject: 'Financial Report - $churchName (Excel)',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error exporting Excel: $e')));
      }
    }
  }

  // Export report to PDF
  Future<void> _exportToPDF(FinancialReport report) async {
    try {
      final churchName = _getChurchName(report.churchId);

      // In a real implementation, you would create PDF file here
      // using the pdf package with proper implementation

      // For now, show a sample implementation message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'PDF export feature will be implemented with proper PDF package',
            ),
          ),
        );

        // To simulate sharing
        await Share.share(
          'Financial Report for $churchName - ${DateFormat('MMMM yyyy').format(report.month)}\n'
          'Tithe: RM ${report.tithe.toStringAsFixed(2)}\n'
          'Offerings: RM ${report.offerings.toStringAsFixed(2)}\n'
          'Special: RM ${report.specialOfferings.toStringAsFixed(2)}\n'
          'Total: RM ${report.totalFinancial.toStringAsFixed(2)}',
          subject: 'Financial Report - $churchName (PDF)',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error exporting PDF: $e')));
      }
    }
  }

  // Delete report
  Future<void> _deleteReport(FinancialReport report) async {
    try {
      // Call the service method to delete the report
      await FinancialReportService().deleteReport(report.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report deleted successfully')),
        );
        _loadData(); // Reload data from server
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error deleting report: $e')));
      }
    }
  }

  void _showReportDetails(FinancialReport report) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    final canEdit = _canEditReport(user, report);
    final church = _churches.firstWhere(
      (c) => c.id == report.churchId,
      orElse: () => Church(
        id: '',
        userId: '',
        churchName: 'Unknown',
        elderName: '',
        status: ChurchStatus.organizedChurch,
        elderEmail: '',
        elderPhone: '',
        createdAt: DateTime.now(),
      ),
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      transitionAnimationController: AnimationController(
        duration: const Duration(milliseconds: 400),
        vsync: Navigator.of(context),
      ),
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.85, // Increase height
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.assessment,
                      color: AppColors.primaryLight,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _getChurchName(report.churchId),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          DateFormat('MMMM yyyy').format(report.month),
                          style: TextStyle(
                            fontSize: 14,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            // Action buttons row
            if (canEdit) // Only show if user can edit
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Edit button
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.pop(context); // Close bottom sheet
                          // Small delay to ensure smooth transition
                          await Future.delayed(
                            const Duration(milliseconds: 100),
                          );
                          if (mounted) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FinancialReportEditScreen(
                                  report: report,
                                  church: church,
                                  onUpdate: _loadData,
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryLight,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Delete button
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _showDeleteConfirmation(report);
                        },
                        icon: const Icon(Icons.delete),
                        label: const Text('Delete'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            // Share button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Share button
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final churchName = _getChurchName(report.churchId);
                        final month = DateFormat(
                          'MMMM yyyy',
                        ).format(report.month);
                        final total = report.totalFinancial.toStringAsFixed(2);

                        Share.share(
                          'Financial Report for $churchName - $month\n'
                          '------------------------------------\n'
                          'Tithe: RM ${report.tithe.toStringAsFixed(2)}\n'
                          'Offerings: RM ${report.offerings.toStringAsFixed(2)}\n'
                          'Special: RM ${report.specialOfferings.toStringAsFixed(2)}\n'
                          'Total: RM $total',
                          subject: 'Financial Report - $churchName ($month)',
                        );
                      },
                      icon: const Icon(Icons.share),
                      label: const Text('Share'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue[700],
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 24),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  _buildDetailRow(
                    'Church',
                    _getChurchName(report.churchId),
                    Icons.church,
                  ),
                  _buildDetailRow(
                    'District',
                    _getDistrictName(report.districtId),
                    Icons.location_city,
                  ),
                  _buildDetailRow(
                    'Month',
                    DateFormat('MMMM yyyy').format(report.month),
                    Icons.calendar_today,
                  ),
                  _buildDetailRow(
                    'Status',
                    report.status.toUpperCase(),
                    Icons.info,
                  ),
                  const Divider(height: 32),
                  _buildDetailRow(
                    'Tithe',
                    'RM ${report.tithe.toStringAsFixed(2)}',
                    Icons.account_balance,
                  ),
                  _buildDetailRow(
                    'Offerings',
                    'RM ${report.offerings.toStringAsFixed(2)}',
                    Icons.volunteer_activism,
                  ),
                  _buildDetailRow(
                    'Special Offerings',
                    'RM ${report.specialOfferings.toStringAsFixed(2)}',
                    Icons.card_giftcard,
                  ),
                  const Divider(height: 32),
                  _buildDetailRow(
                    'Total',
                    'RM ${report.totalFinancial.toStringAsFixed(2)}',
                    Icons.calculate,
                    isTotal: true,
                  ),
                  if (report.notes != null && report.notes!.isNotEmpty) ...[
                    const Divider(height: 32),
                    _buildDetailRow('Notes', report.notes!, Icons.note_alt),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Show confirmation dialog before deleting a report
  void _showDeleteConfirmation(FinancialReport report) {
    final churchName = _getChurchName(report.churchId);
    final month = DateFormat('MMMM yyyy').format(report.month);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text(
          'Are you sure you want to delete the financial report for $churchName - $month?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _deleteReport(report);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value,
    IconData icon, {
    bool isTotal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isTotal
                  ? AppColors.primaryLight.withValues(alpha: 0.1)
                  : Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 20,
              color: isTotal ? AppColors.primaryLight : AppColors.primaryLight,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: isTotal ? 18 : 15,
                    fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
                    color: isTotal ? AppColors.primaryLight : Colors.black,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportAllToExcel() async {
    try {
      // Show loading indicator
      setState(() => _isExporting = true);

      String scope = 'All';
      String fileName;

      // Filter name based on selection
      if (_selectedChurchId != null) {
        final church = _churches.firstWhere((c) => c.id == _selectedChurchId);
        scope = church.churchName;
      } else if (_selectedDistrictId != null) {
        final district = _districts.firstWhere(
          (d) => d.id == _selectedDistrictId,
        );
        scope = district.name;
      } else if (_selectedRegionId != null) {
        final region = _regions.firstWhere((r) => r.id == _selectedRegionId);
        scope = region.name;
      }

      // Format file name based on selection and month
      final monthStr = DateFormat('MMM_yyyy').format(_selectedMonth);
      fileName = '${scope}_Financial_Reports_$monthStr.xlsx';

      // Generate Excel file
      final excelFile = excel.Excel.createExcel();
      final excel.Sheet sheet = excelFile['Financial Reports'];

      // Add headers
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0))
          .value = excel.TextCellValue(
        'Church',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 0))
          .value = excel.TextCellValue(
        'Month',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 0))
          .value = excel.TextCellValue(
        'Tithe',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 0))
          .value = excel.TextCellValue(
        'Offerings',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 0))
          .value = excel.TextCellValue(
        'Special Offerings',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 0))
          .value = excel.TextCellValue(
        'Total',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 0))
          .value = excel.TextCellValue(
        'Status',
      );
      sheet
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: 0))
          .value = excel.TextCellValue(
        'Notes',
      );

      // Add data rows
      for (var i = 0; i < _reports.length; i++) {
        final report = _reports[i];
        final church = _churches.firstWhere((c) => c.id == report.churchId);

        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: i + 1),
            )
            .value = excel.TextCellValue(
          church.churchName,
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: i + 1),
            )
            .value = excel.TextCellValue(
          DateFormat('MMM yyyy').format(report.month),
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: i + 1),
            )
            .value = excel.DoubleCellValue(
          report.tithe,
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: i + 1),
            )
            .value = excel.DoubleCellValue(
          report.offerings,
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: i + 1),
            )
            .value = excel.DoubleCellValue(
          report.specialOfferings,
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: i + 1),
            )
            .value = excel.DoubleCellValue(
          report.totalFinancial,
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: i + 1),
            )
            .value = excel.TextCellValue(
          report.status,
        );
        sheet
            .cell(
              excel.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: i + 1),
            )
            .value = excel.TextCellValue(
          report.notes ?? '',
        );
      }

      // Auto-fit columns
      final List<double> columnWidths = [
        20.0,
        15.0,
        12.0,
        12.0,
        12.0,
        12.0,
        12.0,
        30.0,
      ];
      for (var i = 0; i < columnWidths.length; i++) {
        sheet.setColumnWidth(i, columnWidths[i]);
      }

      // Get directory for saving file
      final directory = await getApplicationDocumentsDirectory();
      final filePath = '${directory.path}/$fileName';

      // Save the Excel file
      final fileBytes = excelFile.save();
      if (fileBytes != null) {
        final file = File(filePath);
        await file.writeAsBytes(fileBytes);

        // Show bottom sheet with sharing options
        if (mounted) {
          _showExportCompleteOptions(filePath, fileName);
        }
      } else {
        throw Exception('Failed to generate Excel file');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error exporting to Excel: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _exportAllToPDF() async {
    try {
      // Show loading indicator
      setState(() => _isExporting = true);

      String scope = 'All';
      String fileName;

      // Filter name based on selection
      if (_selectedChurchId != null) {
        final church = _churches.firstWhere((c) => c.id == _selectedChurchId);
        scope = church.churchName;
      } else if (_selectedDistrictId != null) {
        final district = _districts.firstWhere(
          (d) => d.id == _selectedDistrictId,
        );
        scope = district.name;
      } else if (_selectedRegionId != null) {
        final region = _regions.firstWhere((r) => r.id == _selectedRegionId);
        scope = region.name;
      }

      // Format file name based on selection and month
      final monthStr = DateFormat('MMM_yyyy').format(_selectedMonth);
      fileName = '${scope}_Financial_Reports_$monthStr.pdf';

      // Create PDF document
      final pdf = pw.Document();

      // Add page with financial report data
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          header: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Financial Reports',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Scope: $scope',
                  style: const pw.TextStyle(fontSize: 14),
                ),
                pw.Text(
                  'Period: ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
                  style: const pw.TextStyle(fontSize: 14),
                ),
                pw.SizedBox(height: 16),
                pw.Divider(),
              ],
            );
          },
          footer: (pw.Context context) {
            return pw.Container(
              alignment: pw.Alignment.centerRight,
              margin: const pw.EdgeInsets.only(top: 20),
              child: pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 12),
              ),
            );
          },
          build: (pw.Context context) {
            // Table header
            final headers = [
              'Church',
              'Month',
              'Tithe',
              'Offerings',
              'Special\nOfferings',
              'Total',
              'Status',
            ];

            // Table data
            final data = _reports.map((report) {
              final church = _churches.firstWhere(
                (c) => c.id == report.churchId,
              );
              return [
                church.churchName,
                DateFormat('MMM yyyy').format(report.month),
                'RM ${report.tithe.toStringAsFixed(2)}',
                'RM ${report.offerings.toStringAsFixed(2)}',
                'RM ${report.specialOfferings.toStringAsFixed(2)}',
                'RM ${report.totalFinancial.toStringAsFixed(2)}',
                report.status,
              ];
            }).toList();

            // Create table with header and data rows
            return [
              pw.Table.fromTextArray(
                headers: headers,
                data: data,
                border: null,
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                ),
                cellHeight: 30,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                  5: pw.Alignment.centerRight,
                  6: pw.Alignment.center,
                },
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                'Notes:',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              pw.SizedBox(height: 10),
              // Add notes section for each report
              ...List<pw.Widget>.generate(_reports.length, (index) {
                final report = _reports[index];
                final church = _churches.firstWhere(
                  (c) => c.id == report.churchId,
                );

                if (report.notes != null && report.notes!.isNotEmpty) {
                  return pw.Container(
                    margin: const pw.EdgeInsets.only(bottom: 10),
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey300),
                      borderRadius: const pw.BorderRadius.all(
                        pw.Radius.circular(5),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          '${church.churchName} (${DateFormat('MMM yyyy').format(report.month)}):',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(report.notes ?? ''),
                      ],
                    ),
                  );
                } else {
                  return pw.SizedBox(); // Empty container if no notes
                }
              }),
            ];
          },
        ),
      );

      // Get directory for saving file
      final directory = await getApplicationDocumentsDirectory();
      final filePath = '${directory.path}/$fileName';

      // Save the PDF file
      final file = File(filePath);
      await file.writeAsBytes(await pdf.save());

      // Show bottom sheet with sharing options
      if (mounted) {
        _showExportCompleteOptions(filePath, fileName);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error exporting to PDF: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<Map<String, dynamic>?> _showExportOptionsDialog() async {
    String selectedFilter =
        'current'; // current (filtered), month, region, district, church, all
    String? selectedRegionId;
    String? selectedDistrictId;
    String? selectedChurchId;
    DateTime? selectedMonth = _selectedMonth;

    return await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          height: MediaQuery.of(context).size.height * 0.75,
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.filter_alt,
                        color: AppColors.primaryLight,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Export Options',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Choose what to export',
                            style: TextStyle(fontSize: 14, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Options list
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildExportOption(
                      'Current View',
                      'Export currently filtered/selected data',
                      Icons.filter_list,
                      selectedFilter == 'current',
                      () => setModalState(() => selectedFilter = 'current'),
                    ),
                    _buildExportOption(
                      'Specific Month',
                      'Export all reports for a specific month',
                      Icons.calendar_month,
                      selectedFilter == 'month',
                      () => setModalState(() => selectedFilter = 'month'),
                    ),
                    _buildExportOption(
                      'By Region',
                      'Export all reports from a specific region',
                      Icons.map,
                      selectedFilter == 'region',
                      () => setModalState(() => selectedFilter = 'region'),
                    ),
                    _buildExportOption(
                      'By District',
                      'Export all reports from a specific district',
                      Icons.location_city,
                      selectedFilter == 'district',
                      () => setModalState(() => selectedFilter = 'district'),
                    ),
                    _buildExportOption(
                      'By Church',
                      'Export reports from a specific church',
                      Icons.church,
                      selectedFilter == 'church',
                      () => setModalState(() => selectedFilter = 'church'),
                    ),
                    _buildExportOption(
                      'All Records',
                      'Export all available financial reports',
                      Icons.all_inclusive,
                      selectedFilter == 'all',
                      () => setModalState(() => selectedFilter = 'all'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Continue button
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      String scope = '';
                      switch (selectedFilter) {
                        case 'current':
                          scope = _getCurrentScopeDescription();
                          break;
                        case 'month':
                          scope =
                              'Month: ${DateFormat('MMMM yyyy').format(selectedMonth ?? DateTime.now())}';
                          break;
                        case 'region':
                          scope = 'All regions';
                          break;
                        case 'district':
                          scope = 'All districts';
                          break;
                        case 'church':
                          scope = 'All churches';
                          break;
                        case 'all':
                          scope = 'All records';
                          break;
                      }
                      Navigator.pop(context, {
                        'filter': selectedFilter,
                        'scope': scope,
                        'regionId': selectedRegionId,
                        'districtId': selectedDistrictId,
                        'churchId': selectedChurchId,
                        'month': selectedMonth,
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryLight,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('CONTINUE TO EXPORT FORMAT'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExportOption(
    String title,
    String subtitle,
    IconData icon,
    bool isSelected,
    VoidCallback onTap,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: isSelected ? 4 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? AppColors.primaryLight : Colors.grey[300]!,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primaryLight.withValues(alpha: 0.1)
                      : Colors.grey[200],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: isSelected ? AppColors.primaryLight : Colors.grey[600],
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? AppColors.primaryLight
                            : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle,
                  color: AppColors.primaryLight,
                  size: 24,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _getCurrentScopeDescription() {
    if (_selectedChurchId != null) {
      final church = _churches.firstWhere((c) => c.id == _selectedChurchId);
      return church.churchName;
    } else if (_selectedDistrictId != null) {
      final district = _districts.firstWhere(
        (d) => d.id == _selectedDistrictId,
      );
      return '${district.name} district';
    } else if (_selectedRegionId != null) {
      final region = _regions.firstWhere((r) => r.id == _selectedRegionId);
      return '${region.name} region';
    }
    return 'All churches';
  }

  Future<void> _showExportConfirmation() async {
    // First, show export options dialog
    final exportConfig = await _showExportOptionsDialog();
    if (exportConfig == null) return;

    String scope = exportConfig['scope'] as String;
    final month = DateFormat('MMMM yyyy').format(_selectedMonth);

    final exportType = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with title
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.file_download,
                    color: AppColors.primaryLight,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Export Reports',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Choose export format',
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Export details
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Scope: $scope'),
                  const SizedBox(height: 5),
                  Text('Period: $month'),
                  const SizedBox(height: 5),
                  Text('Total reports: ${_reports.length}'),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Export options
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.table_chart),
                    label: const Text('EXCEL'),
                    onPressed: () => Navigator.pop(context, 'excel'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green[700],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('PDF'),
                    onPressed: () => Navigator.pop(context, 'pdf'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red[700],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('CANCEL'),
              ),
            ),
          ],
        ),
      ),
    );

    if (exportType == 'excel') {
      _exportAllToExcel();
    } else if (exportType == 'pdf') {
      _exportAllToPDF();
    }
  }

  void _showExportCompleteOptions(String filePath, String fileName) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with success icon
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.check_circle,
                    color: Colors.green,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Export Complete',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'File saved as $fileName',
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // File location info
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'File Location:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    filePath,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Share option
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.share),
                label: const Text('SHARE FILE'),
                onPressed: () {
                  Navigator.pop(context);
                  Share.shareXFiles(
                    [XFile(filePath)],
                    subject: 'Financial Report',
                    text: 'Sharing financial report: $fileName',
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLight,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Close button
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('CLOSE'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Show dialog to add new report
  void _showAddReportDialog(UserModel? user) {
    if (user == null) return;

    // Determine which churches the user can create reports for
    List<Church> availableChurches = [];

    if (user.userRole == UserRole.districtPastor && user.district != null) {
      // District pastors can add reports for any church in their district
      availableChurches = _churches
          .where((church) => church.districtId == user.district)
          .toList();
    } else if (user.userRole == UserRole.churchTreasurer &&
        user.churchId != null) {
      // Church treasurers can only add reports for their church
      availableChurches = _churches
          .where((church) => church.id == user.churchId)
          .toList();
    } else {
      // Admins and super admins can add reports for any church
      availableChurches = _churches;
    }

    if (availableChurches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No churches available to create reports'),
        ),
      );
      return;
    }

    // Selected date for the report (defaults to current selected month)
    DateTime selectedReportDate = _selectedMonth;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.add_chart,
                        color: AppColors.primaryLight,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Add Financial Report',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            DateFormat(
                              'dd MMM yyyy',
                            ).format(selectedReportDate),
                            style: TextStyle(
                              fontSize: 14,
                              color: Theme.of(
                                context,
                              ).textTheme.bodySmall?.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Date selector
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: InkWell(
                  onTap: () async {
                    final pickedDate = await showDatePicker(
                      context: context,
                      initialDate: selectedReportDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      helpText: 'Select Report Date',
                    );
                    if (pickedDate != null) {
                      setModalState(() {
                        selectedReportDate = pickedDate;
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryLight.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.calendar_today,
                            color: AppColors.primaryLight,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Report Date',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.color,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                DateFormat(
                                  'EEEE, dd MMMM yyyy',
                                ).format(selectedReportDate),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.edit_calendar,
                          color: AppColors.primaryLight,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Instruction text
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Select a church to create a financial report',
                  style: TextStyle(
                    color: Theme.of(context).textTheme.bodySmall?.color,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              // Scrollable church list
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: availableChurches.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final church = availableChurches[index];
                    return Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Theme.of(context).dividerColor),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.pop(context);
                          _navigateToAddReport(church, selectedReportDate);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.church,
                                  color: AppColors.primaryLight,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      church.churchName,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.location_city,
                                          size: 14,
                                          color: Theme.of(
                                            context,
                                          ).textTheme.bodySmall?.color,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _getDistrictName(church.districtId),
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Theme.of(
                                              context,
                                            ).textTheme.bodySmall?.color,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_ios,
                                size: 16,
                                color: Theme.of(context).dividerColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Navigate to add/edit report screen
  void _navigateToAddReport(Church church, DateTime reportDate) async {
    // Normalize the date to the first day of the month for monthly reports
    // But keep the full date for potential weekly reports
    final monthDate = DateTime(reportDate.year, reportDate.month, 1);

    // Check if report already exists for this church and month
    final existingReport = await _reportService.getReportByChurchAndMonth(
      church.id,
      monthDate,
    );

    if (existingReport != null) {
      // Report exists, navigate to edit screen
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => FinancialReportEditScreen(
              report: existingReport,
              church: church,
              onUpdate: _loadData,
            ),
          ),
        );
      }
    } else {
      // Create new report with the selected date
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.user;

      final newReport = FinancialReport(
        id: '', // Will be generated by Firestore
        churchId: church.id,
        districtId: church.districtId,
        regionId: church.regionId,
        missionId: church.missionId,
        month: reportDate, // Use the selected date instead of _selectedMonth
        year: reportDate.year,
        tithe: 0,
        offerings: 0,
        specialOfferings: 0,
        status: 'draft',
        submittedBy: currentUser?.uid ?? '',
        submittedAt: DateTime.now(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => FinancialReportEditScreen(
              report: newReport,
              church: church,
              onUpdate: _loadData,
            ),
          ),
        );
      }
    }
  }

  /// Natural sort comparison for regions (handles numbers correctly)
  /// Example: Region 1, Region 2, Region 3... Region 10 (not 1, 10, 2, 3)
  int _naturalSort(Region a, Region b) {
    final aName = a.name.toLowerCase();
    final bName = b.name.toLowerCase();

    // Extract numbers from the names
    final aMatch = RegExp(r'(\d+)').firstMatch(aName);
    final bMatch = RegExp(r'(\d+)').firstMatch(bName);

    // If both have numbers, compare numerically
    if (aMatch != null && bMatch != null) {
      final aNum = int.parse(aMatch.group(0)!);
      final bNum = int.parse(bMatch.group(0)!);
      if (aNum != bNum) {
        return aNum.compareTo(bNum);
      }
    }

    // Fall back to alphabetical comparison
    return aName.compareTo(bName);
  }

  /// Get user name from cache or fetch from Firestore
  Future<String> _getUserName(String userId) async {
    // Return from cache if available
    if (_userNameCache.containsKey(userId)) {
      return _userNameCache[userId]!;
    }

    // Fetch from Firestore
    try {
      final user = await _userService.getUser(userId);
      final userName = user?.displayName ?? 'Unknown User';
      _userNameCache[userId] = userName;
      return userName;
    } catch (e) {
      debugPrint('Error fetching user name for $userId: $e');
      _userNameCache[userId] = 'Unknown User';
      return 'Unknown User';
    }
  }
}
