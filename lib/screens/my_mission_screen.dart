import 'package:pastor_report/utils/collection_totals.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:excel/excel.dart' as excel_pkg;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/services/financial_report_service.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/staff_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/optimized_data_service.dart';
import 'package:pastor_report/services/borang_b_firestore_service.dart';
import 'package:pastor_report/services/church_ledger_service.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/models/district_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/models/financial_report_model.dart';
import 'package:pastor_report/models/borang_b_model.dart';
import 'package:pastor_report/screens/treasurer/financial_report_form.dart';
import 'package:pastor_report/screens/admin/financial_reports_screen.dart';
import 'package:pastor_report/screens/borang_b_screen.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/utils/app_colors.dart' as AppColorUtils;

enum ViewLevel { mission, district, church }

class MyMissionScreen extends StatefulWidget {
  const MyMissionScreen({super.key});

  @override
  State<MyMissionScreen> createState() => _MyMissionScreenState();
}

class _MyMissionScreenState extends State<MyMissionScreen> {
  final FinancialReportService _financialService =
      FinancialReportService.instance;
  final DistrictService _districtService = DistrictService.instance;
  final ChurchService _churchService = ChurchService.instance;
  final StaffService _staffService = StaffService.instance;
  final BorangBFirestoreService _borangBService =
      BorangBFirestoreService.instance;

  bool _isLoading = false;
  bool _dataLoaded = false;
  Map<String, double> _financialData = {};
  Map<String, double> _borangBFinancialData = {};
  Map<String, double> _ytdFinancialData = {};
  int _totalBorangBReports = 0;
  int _collectionReviewCount = 0;
  String _collectionMissionId = '';
  bool _financeUnavailable = false;
  int _totalDistricts = 0;
  int _totalChurches = 0;
  int _totalStaff = 0;
  int _totalMembers = 0;
  int _churchesWithReports = 0;
  DateTime _selectedMonth = DateTime.now();

  // Detailed discrepancy tracking
  List<Map<String, dynamic>> _churchDiscrepancies = [];
  int _churchesWithBothReports = 0;
  int _churchesWithOnlyTreasurer = 0;
  int _churchesWithOnlyBorangB = 0;
  int _churchesWithDiscrepancies = 0;

  // Borang B Ministry Statistics
  int _totalBaptisms = 0;
  int _totalProfessions = 0;
  int _totalVisitations = 0;
  int _totalLiterature = 0;
  int _totalSabbathServices = 0;
  int _totalBibleStudies = 0;
  int _totalPrayerMeetings = 0;
  int _totalEvangelisticMeetings = 0;
  int _totalWeddings = 0;
  int _totalFunerals = 0;
  int _totalDedications = 0;
  int _totalMembersBeginning = 0;
  int _totalMembersEnd = 0;
  int _totalHomeVisitations = 0;
  int _totalHospitalVisitations = 0;
  int _totalPrisonVisitations = 0;

  // View level controls
  ViewLevel _viewLevel = ViewLevel.mission;
  List<District> _allDistricts = [];
  List<Church> _allChurches = [];
  String? _selectedDistrictId;
  String? _selectedChurchId;

  // Borang B submission status for district pastors
  BorangBData? _districtPastorBorangB; // null = not checked yet / not submitted

  // Mission selector for super admin
  String? _overrideMissionId; // Super admin can override to view other missions

  // Realtime stream subscriptions
  StreamSubscription<List<FinancialReport>>? _financialSub;
  StreamSubscription<List<BorangBData>>? _borangBSub;
  List<FinancialReport> _cachedFinancialReports = [];
  List<BorangBData> _cachedBorangBReports = [];

  // Helper method to convert mission ID to name using MissionService
  String _getMissionNameFromId(String? missionId) {
    return MissionService().getMissionNameById(missionId);
  }

  // Method to reload data when mission changes
  Future<void> _reloadMissionData() async {
    debugPrint('🔄 Reloading mission data - resetting flags');
    _financialSub?.cancel();
    _borangBSub?.cancel();
    _financialSub = null;
    _borangBSub = null;
    setState(() {
      _dataLoaded = false;
      _isLoading = false;
      _allDistricts = [];
      _allChurches = [];
      _financialData = {};
      _ytdFinancialData = {};
      _borangBFinancialData = {};
      _cachedFinancialReports = [];
      _financeUnavailable = false;
      _cachedBorangBReports = [];
      _totalDistricts = 0;
      _totalChurches = 0;
      _totalStaff = 0;
      _totalMembers = 0;
      _churchesWithReports = 0;
    });
    await _loadMissionData();
  }

  // Method to refresh view-level data without full mission reload
  Future<void> _refreshViewData() async {
    debugPrint('🔄 Refreshing view-level data');
    if (_isLoading) return;

    setState(() { _isLoading = true; _collectionReviewCount = 0; });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final activeMissionId = _overrideMissionId ?? user?.mission;

      if (activeMissionId != null) {
        // Load data based on current view level
        switch (_viewLevel) {
          case ViewLevel.mission:
            await _loadMissionLevelData(activeMissionId);
            break;
          case ViewLevel.district:
            await _loadDistrictLevelData();
            break;
          case ViewLevel.church:
            await _loadChurchLevelData();
            break;
        }
        // Resubscribe streams for the new view/selection
        if (mounted && user != null) {
          _cachedFinancialReports = [];
          _cachedBorangBReports = [];
          _subscribeToStreams(activeMissionId, user);
        }
      }
    } catch (e) {
      debugPrint('❌ Error refreshing view data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    // Don't load data here - wait for didChangeDependencies
  }

  @override
  void dispose() {
    _financialSub?.cancel();
    _borangBSub?.cancel();
    super.dispose();
  }

  /// Subscribe to Firestore realtime streams for the current view level.
  /// Streams return ALL reports for the context; month filtering is done in-memory
  /// so month changes don't require resubscription.
  void _subscribeToStreams(String activeMissionId, UserModel user) {
    _financialSub?.cancel();
    _borangBSub?.cancel();
    _financialSub = null;
    _borangBSub = null;

    switch (_viewLevel) {
      case ViewLevel.district:
        if (_selectedDistrictId == null) return;
        _financialSub = _financialService
            .streamDistrictCollections(_selectedDistrictId!, _allChurches.where((church) => church.districtId == _selectedDistrictId).map((church) => church.id).toList())
            .listen((reports) {
          _cachedFinancialReports = reports;
          _financeUnavailable = false;
          _aggregateFromCache();
        }, onError: (e) { if (mounted) setState(() => _financeUnavailable = true); debugPrint('Financial stream error: $e'); });

        _borangBSub = _borangBService
            .streamReportsByDistrict(_selectedDistrictId!)
            .listen((reports) {
          _cachedBorangBReports = reports;
          _aggregateFromCache();
        }, onError: (e) => debugPrint('❌ Borang B stream error: $e'));
        break;

      case ViewLevel.mission:
        _financialSub = _financialService
            .streamReportsByMission(activeMissionId)
            .listen((reports) {
          _cachedFinancialReports = reports;
          _financeUnavailable = false;
          _aggregateFromCache();
        }, onError: (e) { if (mounted) setState(() => _financeUnavailable = true); debugPrint('Financial stream error: $e'); });

        _borangBSub = _borangBService
            .streamReportsByMission(activeMissionId)
            .listen((reports) {
          _cachedBorangBReports = reports;
          _aggregateFromCache();
        }, onError: (e) => debugPrint('❌ Borang B stream error: $e'));
        break;

      case ViewLevel.church:
        if (_selectedChurchId == null) return;
        _financialSub = _financialService
            .streamReportsByChurch(_selectedChurchId!)
            .listen((reports) {
          _cachedFinancialReports = reports;
          _financeUnavailable = false;
          _aggregateFromCache();
        }, onError: (e) { if (mounted) setState(() => _financeUnavailable = true); debugPrint('Financial stream error: $e'); });
        _cachedBorangBReports = [];
        break;
    }
    debugPrint('🔴 Streams subscribed — view: $_viewLevel');
  }

  List<FinancialReport> _prepareCollections(Iterable<FinancialReport> records) {
    final missionId = _overrideMissionId ?? _collectionMissionId;
    final selected = prepareCollectionReports(records, _allChurches, _allDistricts,
        [missionId, _getMissionNameFromId(missionId)]);
    if (selected.issues.length > _collectionReviewCount) {
      _collectionReviewCount = selected.issues.length;
    }
    return selected.reports.where((report) => _viewLevel == ViewLevel.mission ||
        (_viewLevel == ViewLevel.district && report.districtId == _selectedDistrictId) ||
        (_viewLevel == ViewLevel.church && report.churchId == _selectedChurchId)).toList();
  }

  /// Re-filter and re-aggregate the cached stream data for the selected month.
  /// Called on every stream event and on month change (no new Firestore query needed).
  void _aggregateFromCache() {
    if (!mounted) return;
    _collectionReviewCount = 0;
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    // Monthly filter (Comparison section + Borang B ministry stats)
    final monthlyFinancial = _prepareCollections(_cachedFinancialReports)
        .where((r) =>
            r.month.year == _selectedMonth.year &&
            r.month.month == _selectedMonth.month)
        .toList();

    // YTD filter Jan–selectedMonth (Financial Summary)
    final ytdFinancial = _prepareCollections(_cachedFinancialReports)
        .where((r) =>
            r.month.year == _selectedMonth.year &&
            r.month.month <= _selectedMonth.month)
        .toList();

    // Monthly Borang B
    final monthlyBorangB = _cachedBorangBReports
        .where((r) =>
            r.month.year == _selectedMonth.year &&
            r.month.month == _selectedMonth.month)
        .toList();

    // Monthly Treasurer aggregates
    double trTithe = 0, trOfferings = 0, trSpecial = 0;
    for (final r in monthlyFinancial) {
      trTithe += r.tithe;
      trOfferings += r.offerings;
      trSpecial += r.specialOfferings;
    }

    // YTD Treasurer aggregates
    double ytdTithe = 0, ytdOfferings = 0, ytdSpecial = 0;
    for (final r in ytdFinancial) {
      ytdTithe += r.tithe;
      ytdOfferings += r.offerings;
      ytdSpecial += r.specialOfferings;
    }

    // Monthly Borang B aggregates
    final borangBTithe = monthlyBorangB.fold<double>(0.0, (s, r) => s + r.tithe);
    final borangBOfferings = monthlyBorangB.fold<double>(0.0, (s, r) => s + r.offerings);

    // Churches that have reported this month
    final Set<String> reportedIds = {};
    for (var r in monthlyFinancial) {
      if (r.churchId.isNotEmpty) reportedIds.add(r.churchId);
    }
    for (var r in monthlyBorangB) {
      if (r.churchId != null && r.churchId!.isNotEmpty) reportedIds.add(r.churchId!);
    }

    // Borang B status card for district pastor
    BorangBData? dpBorangB;
    if (user?.userRole == UserRole.districtPastor) {
      dpBorangB = monthlyBorangB.cast<BorangBData?>().firstWhere(
        (r) =>
            r!.month.year == _selectedMonth.year &&
            r.month.month == _selectedMonth.month,
        orElse: () => null,
      );
    }

    setState(() {
      _financialData = {
        'tithe': trTithe,
        'offerings': trOfferings,
        'specialOfferings': trSpecial,
        'custom': collectionTotals(monthlyFinancial)['custom']!,
        'total': collectionTotals(monthlyFinancial)['total']!,
      };
      _ytdFinancialData = {
        'tithe': ytdTithe,
        'offerings': ytdOfferings,
        'specialOfferings': ytdSpecial,
        'custom': collectionTotals(ytdFinancial)['custom']!,
        'total': collectionTotals(ytdFinancial)['total']!,
      };
      _borangBFinancialData = {
        'tithe': borangBTithe,
        'offerings': borangBOfferings,
        'total': borangBTithe + borangBOfferings,
      };
      _churchesWithReports = reportedIds.length;
      _totalBorangBReports = monthlyBorangB.length;
      _districtPastorBorangB = dpBorangB;

      _totalBaptisms = monthlyBorangB.fold<int>(0, (s, r) => s + r.baptisms);
      _totalProfessions = monthlyBorangB.fold<int>(0, (s, r) => s + r.professionOfFaith);
      _totalVisitations = monthlyBorangB.fold<int>(0, (s, r) => s + r.totalVisitations);
      _totalLiterature = monthlyBorangB.fold<int>(0, (s, r) => s + r.totalLiterature);
      _totalSabbathServices = monthlyBorangB.fold<int>(0, (s, r) => s + r.sabbathServices);
      _totalBibleStudies = monthlyBorangB.fold<int>(0, (s, r) => s + r.bibleStudies);
      _totalPrayerMeetings = monthlyBorangB.fold<int>(0, (s, r) => s + r.prayerMeetings);
      _totalEvangelisticMeetings = monthlyBorangB.fold<int>(0, (s, r) => s + r.evangelisticMeetings);
      _totalWeddings = monthlyBorangB.fold<int>(0, (s, r) => s + r.weddings);
      _totalFunerals = monthlyBorangB.fold<int>(0, (s, r) => s + r.funerals);
      _totalDedications = monthlyBorangB.fold<int>(0, (s, r) => s + r.dedications);
      _totalMembersBeginning = monthlyBorangB.fold<int>(0, (s, r) => s + r.membersBeginning);
      _totalMembersEnd = monthlyBorangB.fold<int>(0, (s, r) => s + r.membersEnd);
      _totalHomeVisitations = monthlyBorangB.fold<int>(0, (s, r) => s + r.homeVisitations);
      _totalHospitalVisitations = monthlyBorangB.fold<int>(0, (s, r) => s + r.hospitalVisitations);
      _totalPrisonVisitations = monthlyBorangB.fold<int>(0, (s, r) => s + r.prisonVisitations);
    });

    // Discrepancy analysis for mission view (computation only, no async I/O)
    if (_viewLevel == ViewLevel.mission && _allChurches.isNotEmpty) {
      _analyzeChurchDiscrepancies(monthlyFinancial, monthlyBorangB)
          .then((_) { if (mounted) setState(() {}); });
    }

    debugPrint('🔄 Cache aggregated: monthly=${monthlyFinancial.length} reports, YTD=${ytdFinancial.length}, BorangB=${monthlyBorangB.length}');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AuthProvider>(context);
    final isAuthenticated = authProvider.isAuthenticated;

    debugPrint(
        '🔄 MyMissionScreen: didChangeDependencies called - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading, authenticated: $isAuthenticated');

    // Load data when dependencies are ready and either:
    // 1. Data hasn't been loaded yet, OR
    // 2. User just authenticated and data was previously skipped
    if (!_dataLoaded || (isAuthenticated && !_isLoading)) {
      debugPrint('🚀 MyMissionScreen: Starting data load');
      _loadMissionData();
    } else {
      debugPrint(
          '⚠️ MyMissionScreen: Data already loaded - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading');
    }
  }

  Future<void> _loadMissionData() async {
    debugPrint('🚀🚀🚀 MyMissionScreen: _loadMissionData STARTED 🚀🚀🚀');
    debugPrint(
        '📊 MyMissionScreen: _loadMissionData called - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading');

    // Prevent multiple simultaneous data loads
    if (_isLoading || _dataLoaded) {
      debugPrint('⚠️ Data loading already in progress or completed, skipping');
      return;
    }

    setState(() { _isLoading = true; _collectionReviewCount = 0; });
    debugPrint('🔄 MyMissionScreen: Set loading state to true');

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final isAuthenticated = authProvider.isAuthenticated;

      debugPrint(
          '👤 MyMissionScreen: Auth status - authenticated: $isAuthenticated, user: ${user?.displayName ?? 'null'}');

      if (!isAuthenticated || user == null) {
        debugPrint('❌ MyMissionScreen: User not authenticated or user is null');
        setState(() {
          _isLoading = false;
          // DON'T set _dataLoaded = true here, so it will retry when user logs in
        });
        return;
      }
      // Use override mission if set (for super admin), otherwise use user's mission
      final activeMissionId = _overrideMissionId ?? user.mission;

      if (activeMissionId == null) {
        setState(() => _isLoading = false);
        return;
      }

      _collectionMissionId = activeMissionId;
      // Set default view level based on user permissions and assignments
      if (!user.isSuperAdmin &&
          !user.canManageMissions() &&
          !user.canManageDepartments()) {
        // Regular users default to church view if they have a church assigned, otherwise district view
        if (user.churchId != null && user.churchId!.isNotEmpty) {
          _viewLevel = ViewLevel.church;
        } else if (_viewLevel == ViewLevel.mission) {
          _viewLevel = ViewLevel.district;
        }
      }

      final missionName = _getMissionNameFromId(activeMissionId);
      debugPrint(
          '📊 Loading data for mission: $missionName ($activeMissionId), View: $_viewLevel, User: ${user.displayName} (${user.userRole.displayName})');

      // Load districts and churches based on user permissions and assignments
      if (user.isSuperAdmin || user.canManageMissions() || user.isDirector || user.isOfficer || user.isMinisterialSecretary) {
        // Leadership sees all districts and churches in the mission
        // Load districts and churches in parallel for better performance
        final results = await Future.wait([
          _districtService.getDistrictsByMission(activeMissionId),
          _churchService.getChurchesByMission(activeMissionId),
        ]);

        _allDistricts = results[0] as List<District>;
        _allChurches = results[1] as List<Church>;

        debugPrint(
            '📍 Found ${_allDistricts.length} districts for mission $activeMissionId');
        debugPrint('⛪ Found ${_allChurches.length} churches total');
      } else {
        // Regular users see data based on their assignments
        if (user.churchId != null && user.churchId!.isNotEmpty) {
          // Check if user is a pastor - pastors should see all churches in their district
          final bool isPastor = user.roleTitle != null &&
              (user.roleTitle!.contains('Pastor') ||
                  user.roleTitle!.contains('pastor'));

          if (isPastor) {
            // Pastors can see all churches in their district
            final userChurch =
                await _churchService.getChurchById(user.churchId!);
            if (userChurch != null && userChurch.districtId != null) {
              final churchDistrict = await _districtService
                  .getDistrictById(userChurch.districtId!);
              if (churchDistrict != null) {
                _allDistricts = [churchDistrict];
                _allChurches = await _churchService
                    .getChurchesByDistrict(userChurch.districtId!);
                debugPrint(
                    '👨‍🏫 Pastor ${user.displayName} assigned to district: ${churchDistrict.name} (${_allChurches.length} churches)');

                // For pastors, don't auto-select a specific church - let them choose
                // Auto-select district for district view
                if (_viewLevel == ViewLevel.district) {
                  _selectedDistrictId = churchDistrict.id;
                }
              } else {
                _allDistricts = [];
                _allChurches = [];
                debugPrint('⚠️ Pastor church district not found');
              }
            } else {
              _allDistricts = [];
              _allChurches = [];
              debugPrint('⚠️ Pastor church not found or has no district');
            }
          } else {
            // Non-pastor users with specific church assignment (e.g., church treasurers)
            final userChurch =
                await _churchService.getChurchById(user.churchId!);
            if (userChurch != null && userChurch.districtId != null) {
              // Get the district for this church
              final churchDistrict = await _districtService
                  .getDistrictById(userChurch.districtId!);
              if (churchDistrict != null) {
                _allDistricts = [churchDistrict];
                _allChurches = [userChurch];
                debugPrint(
                    '📍 User assigned to church: ${userChurch.churchName} in district: ${churchDistrict.name}');

                // Auto-select user's church for church view
                if (_viewLevel == ViewLevel.church) {
                  _selectedChurchId = user.churchId;
                }
                // Also set district for district view
                if (_viewLevel == ViewLevel.district) {
                  _selectedDistrictId = churchDistrict.id;
                }
              } else {
                _allDistricts = [];
                _allChurches = [];
                debugPrint('⚠️ Church district not found');
              }
            } else {
              _allDistricts = [];
              _allChurches = [];
              debugPrint('⚠️ User church not found or has no district');
            }
          }
        } else if (user.district != null && user.district!.isNotEmpty) {
          // User has district assigned but no specific church
          final userDistrict =
              await _districtService.getDistrictById(user.district!);
          if (userDistrict != null) {
            _allDistricts = [userDistrict];
            _allChurches =
                await _churchService.getChurchesByDistrict(user.district!);
            debugPrint(
                '📍 User assigned to district: ${userDistrict.name} (${userDistrict.id})');
            debugPrint(
                '⛪ Found ${_allChurches.length} churches in user\'s district');

            // Auto-select user's district for district view
            if (_viewLevel == ViewLevel.district) {
              _selectedDistrictId = user.district;
            }
          } else {
            _allDistricts = [];
            _allChurches = [];
            debugPrint('⚠️ User district not found');
          }
        } else {
          _allDistricts = [];
          _allChurches = [];
          debugPrint('⚠️ User has no district or church assigned');
        }
      }

      // Sanitize selections to avoid duplicate dropdown values
      _ensureValidSelections(user);

      // Load data based on view level
      switch (_viewLevel) {
        case ViewLevel.mission:
          await _loadMissionLevelData(activeMissionId);
          break;
        case ViewLevel.district:
          await _loadDistrictLevelData();
          break;
        case ViewLevel.church:
          await _loadChurchLevelData();
          break;
      }

      // Start realtime streams — after districts/churches are loaded so
      // _aggregateFromCache can reference _allChurches immediately.
      if (mounted) {
        _subscribeToStreams(activeMissionId, user);
      }

      // Only mark as loaded if we successfully completed
      if (mounted) {
        _dataLoaded = true; // Mark data as loaded to prevent re-loading
        debugPrint(
            '✅✅✅ MyMissionScreen: Data loading COMPLETED - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading ✅✅✅');
      }
    } catch (e) {
      debugPrint('❌ Error loading mission data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadMissionLevelData(String missionId) async {
    debugPrint('📊 Loading mission level data');

    _totalDistricts = _allDistricts.length;
    _totalChurches = _allChurches.length;
    _totalMembers =
        _allChurches.fold<int>(0, (sum, c) => sum + (c.memberCount ?? 0));

    // Load staff count
    final staff = await _staffService.getStaffByMission(missionId);
    _totalStaff = staff.length;

    // Count reported churches from BOTH Treasurer and Borang B reports
    int reportedChurches = 0;
    try {
      // Get all treasurer reports for this mission
      final treasurerReports = await _financialService.getReportsByMonth(
        _selectedMonth,
        missionId: missionId,
      );

      // Get all Borang B reports for this mission
      final borangBReports = await _borangBService.getReportsByMissionAndMonth(
        missionId,
        _selectedMonth.year,
        _selectedMonth.month,
      );

      // Count unique churches that have EITHER type of report
      final Set<String> churchesWithReports = {};

      for (var report in treasurerReports) {
        if (report.churchId.isNotEmpty) {
          churchesWithReports.add(report.churchId);
        }
      }

      for (var report in borangBReports) {
        if (report.churchId != null && report.churchId!.isNotEmpty) {
          churchesWithReports.add(report.churchId!);
        }
      }

      reportedChurches = churchesWithReports.length;
      debugPrint('📊 Churches with Treasurer reports: ${treasurerReports.where((r) => r.churchId.isNotEmpty).length}');
      debugPrint('📊 Churches with Borang B reports: ${borangBReports.where((r) => r.churchId != null && r.churchId!.isNotEmpty).length}');
      debugPrint('📊 Total unique churches with reports: $reportedChurches');
    } catch (e) {
      debugPrint('⚠️ Could not count reports: $e');
    }
    _churchesWithReports = reportedChurches;

    // Load financial data from TREASURER reports and BORANG B reports in parallel
    try {
      debugPrint(
          '🔍 Querying financial data for missionId: $missionId, month: $_selectedMonth');
      debugPrint(
          '🔍 Month for query: year=${_selectedMonth.year}, month=${_selectedMonth.month}');

      final results = await Future.wait([
        _financialService.getMissionAggregateByMonth(missionId, _selectedMonth),
        _borangBService.getMissionFinancialByMonth(
            missionId, _selectedMonth.year, _selectedMonth.month),
        _financialService.getReportsByMonth(_selectedMonth,
            missionId: missionId),
        _borangBService.getReportsByMissionAndMonth(
            missionId, _selectedMonth.year, _selectedMonth.month),
      ]);

      _financialData = results[0] as Map<String, double>;
      _borangBFinancialData = results[1] as Map<String, double>;
      final treasurerReports = results[2] as List<FinancialReport>;
      _financialData = collectionTotals(_prepareCollections(treasurerReports));
      final borangBReports = results[3] as List<BorangBData>;

      // YTD Treasurer aggregate for Financial Summary (Jan–selected month)
      final ytdStart = DateTime(_selectedMonth.year, 1, 1);
      final ytdEnd = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0, 23, 59, 59);
      final ytdReports = await _financialService.getReportsByDateRange(
          ytdStart, ytdEnd, missionId: missionId);
      double ytdTithe = 0, ytdOfferings = 0, ytdSpecial = 0;
      for (final r in _prepareCollections(ytdReports)) {
        ytdTithe += r.tithe;
        ytdOfferings += r.offerings;
        ytdSpecial += r.specialOfferings;
      }
      _ytdFinancialData = {
        'tithe': ytdTithe,
        'offerings': ytdOfferings,
        'specialOfferings': ytdSpecial,
        'custom': collectionTotals(_prepareCollections(ytdReports))['custom']!,
        'total': collectionTotals(_prepareCollections(ytdReports))['total']!,
      };
      debugPrint('✅ MISSION YTD Treasurer (summary, Jan–${_selectedMonth.month}/${_selectedMonth.year}): Total=${(ytdTithe + ytdOfferings + ytdSpecial).toStringAsFixed(2)}');

      debugPrint('✅ MISSION Level - Treasurer Financial data loaded:');
      debugPrint('   Tithe: RM ${(_financialData['tithe'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('   Offerings: RM ${(_financialData['offerings'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('   Special Offerings: RM ${(_financialData['specialOfferings'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('   Total: RM ${(_financialData['total'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('✅ MISSION Level - Borang B Financial data loaded:');
      debugPrint('   Tithe: RM ${(_borangBFinancialData['tithe'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('   Offerings: RM ${(_borangBFinancialData['offerings'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('   Total: RM ${(_borangBFinancialData['total'] ?? 0.0).toStringAsFixed(2)}');
      debugPrint('📊 Treasurer reports count: ${treasurerReports.length}');
      debugPrint('📊 Borang B reports raw count: ${borangBReports.length}');

      // Show sample treasurer reports to check missionId
      if (treasurerReports.isNotEmpty) {
        debugPrint('📋 Sample Treasurer Reports (first 3):');
        for (var report in treasurerReports.take(3)) {
          debugPrint('   - Church: ${report.churchId}, MissionID: ${report.missionId}, '
              'Tithe: ${report.tithe}, Offerings: ${report.offerings}');
        }
      } else {
        debugPrint('⚠️ No treasurer reports found for this mission!');
      }

      _totalBorangBReports = borangBReports.length;
      debugPrint('📋 Total Borang B reports set to: $_totalBorangBReports');

      // Aggregate Borang B ministry statistics
      _totalBaptisms =
          borangBReports.fold<int>(0, (sum, r) => sum + r.baptisms);
      _totalProfessions =
          borangBReports.fold<int>(0, (sum, r) => sum + r.professionOfFaith);
      _totalVisitations =
          borangBReports.fold<int>(0, (sum, r) => sum + r.totalVisitations);
      _totalLiterature =
          borangBReports.fold<int>(0, (sum, r) => sum + r.totalLiterature);
      _totalSabbathServices =
          borangBReports.fold<int>(0, (sum, r) => sum + r.sabbathServices);
      _totalBibleStudies =
          borangBReports.fold<int>(0, (sum, r) => sum + r.bibleStudies);
      _totalPrayerMeetings =
          borangBReports.fold<int>(0, (sum, r) => sum + r.prayerMeetings);
      _totalEvangelisticMeetings =
          borangBReports.fold<int>(0, (sum, r) => sum + r.evangelisticMeetings);
      _totalWeddings =
          borangBReports.fold<int>(0, (sum, r) => sum + r.weddings);
      _totalFunerals =
          borangBReports.fold<int>(0, (sum, r) => sum + r.funerals);
      _totalDedications =
          borangBReports.fold<int>(0, (sum, r) => sum + r.dedications);
      _totalMembersBeginning =
          borangBReports.fold<int>(0, (sum, r) => sum + r.membersBeginning);
      _totalMembersEnd =
          borangBReports.fold<int>(0, (sum, r) => sum + r.membersEnd);
      _totalHomeVisitations =
          borangBReports.fold<int>(0, (sum, r) => sum + r.homeVisitations);
      _totalHospitalVisitations =
          borangBReports.fold<int>(0, (sum, r) => sum + r.hospitalVisitations);
      _totalPrisonVisitations =
          borangBReports.fold<int>(0, (sum, r) => sum + r.prisonVisitations);

      debugPrint(
          '📊 Borang B Stats - Baptisms: $_totalBaptisms, Professions: $_totalProfessions, Visitations: $_totalVisitations');

      // Analyze church-by-church discrepancies
      await _analyzeChurchDiscrepancies(_prepareCollections(treasurerReports), borangBReports);
    } catch (e) {
      debugPrint('⚠️ Could not load financial data: $e');
      _financialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0
      };
      _ytdFinancialData = {'tithe': 0.0, 'offerings': 0.0, 'specialOfferings': 0.0, 'total': 0.0};
      _borangBFinancialData = {'tithe': 0.0, 'offerings': 0.0, 'total': 0.0};
      _totalBorangBReports = 0;
      _totalBaptisms = 0;
      _totalProfessions = 0;
      _totalVisitations = 0;
      _totalLiterature = 0;
      _totalSabbathServices = 0;
      _totalBibleStudies = 0;
      _totalPrayerMeetings = 0;
      _totalEvangelisticMeetings = 0;
      _totalWeddings = 0;
      _totalFunerals = 0;
      _totalDedications = 0;
      _totalMembersBeginning = 0;
      _totalMembersEnd = 0;
      _totalHomeVisitations = 0;
      _totalHospitalVisitations = 0;
      _totalPrisonVisitations = 0;
      _churchDiscrepancies = [];
    }
  }

  Future<void> _analyzeChurchDiscrepancies(
    List<FinancialReport> treasurerReports,
    List borangBReports,
  ) async {
    _churchDiscrepancies.clear();
    _churchesWithBothReports = 0;
    _churchesWithOnlyTreasurer = 0;
    _churchesWithOnlyBorangB = 0;
    _churchesWithDiscrepancies = 0;

    debugPrint('🔍 Starting DISTRICT-LEVEL Discrepancy Analysis...');
    debugPrint('   - Total districts: ${_allDistricts.length}');
    debugPrint('   - Total churches: ${_allChurches.length}');
    debugPrint('   - Treasurer reports (church-level): ${treasurerReports.length}');
    debugPrint('   - Borang B reports (district-level): ${borangBReports.length}');

    // Group treasurer reports by districtId and aggregate
    final Map<String, Map<String, double>> treasurerByDistrict = {};
    final Map<String, int> churchCountByDistrict = {};
    final Map<String, Set<String>> reportedChurchIdsByDistrict = {};

    for (var report in treasurerReports) {
      // Find the district for this church
      final church = _allChurches.firstWhere(
        (c) => c.id == report.churchId,
        orElse: () => _allChurches.first, // fallback
      );

      if (church.districtId == null || church.districtId!.isEmpty) {
        debugPrint('   ⚠️ Church ${church.churchName} has no districtId');
        continue;
      }

      final districtId = church.districtId!;

      if (!treasurerByDistrict.containsKey(districtId)) {
        treasurerByDistrict[districtId] = {'tithe': 0.0, 'offerings': 0.0};
        churchCountByDistrict[districtId] = 0;
        reportedChurchIdsByDistrict[districtId] = {};
      }

      treasurerByDistrict[districtId]!['tithe'] =
          (treasurerByDistrict[districtId]!['tithe'] ?? 0.0) + report.tithe;
      treasurerByDistrict[districtId]!['offerings'] =
          (treasurerByDistrict[districtId]!['offerings'] ?? 0.0) + report.offerings;
      churchCountByDistrict[districtId] = (churchCountByDistrict[districtId] ?? 0) + 1;
      reportedChurchIdsByDistrict[districtId]!.add(church.id);

      debugPrint('   📝 Added Treasurer report for district $districtId (church: ${church.churchName})');
    }

    // Create Borang B lookup by districtId
    final Map<String, dynamic> borangBByDistrict = {};
    for (var report in borangBReports) {
      if (report.districtId != null && report.districtId!.isNotEmpty) {
        borangBByDistrict[report.districtId!] = report;
        debugPrint('   📋 Borang B report for district: ${report.districtId}');
      }
    }

    // Define thresholds
    const double percentageThreshold = 1.0; // 1% difference threshold
    const double minAmountForPercentage = 10.0; // Use percentage only above $10

    // Analyze each district
    for (var district in _allDistricts) {
      final treasurerData = treasurerByDistrict[district.id];
      final borangBReport = borangBByDistrict[district.id];

      // Get churches in this district
      final churchesInDistrict = _allChurches.where((c) => c.districtId == district.id).toList();
      final totalChurchesInDistrict = churchesInDistrict.length;
      final churchesWithTreasurerReports = churchCountByDistrict[district.id] ?? 0;
      final missingTreasurerReports = totalChurchesInDistrict - churchesWithTreasurerReports;

      // Get list of churches that didn't submit treasurer reports
      final reportedIds = reportedChurchIdsByDistrict[district.id] ?? {};
      final churchesNotReported = churchesInDistrict
          .where((c) => !reportedIds.contains(c.id))
          .toList();

      if (treasurerData != null && borangBReport != null) {
        // Both reports exist
        _churchesWithBothReports += churchesWithTreasurerReports;

        final treasurerTithe = treasurerData['tithe'] ?? 0.0;
        final treasurerOfferings = treasurerData['offerings'] ?? 0.0;
        final treasurerTotal = treasurerTithe + treasurerOfferings;

        final borangBTotal = borangBReport.tithe + borangBReport.offerings;
        final totalDifference = ((treasurerTotal - borangBTotal) * 100).round().abs() / 100;

        // Check individual field differences
        final titheDifference = ((treasurerTithe - borangBReport.tithe) * 100).round().abs() / 100;
        final offeringsDifference = ((treasurerOfferings - borangBReport.offerings) * 100).round().abs() / 100;

        // Calculate percentage based on the LARGER value for accuracy
        final largerTotal = treasurerTotal > borangBTotal ? treasurerTotal : borangBTotal;
        final discrepancyPercent = largerTotal > 0
            ? (totalDifference / largerTotal * 100)
            : 0.0;

        // Determine if there's a discrepancy
        bool hasDiscrepancy;
        if (largerTotal >= minAmountForPercentage) {
          hasDiscrepancy = discrepancyPercent > percentageThreshold;
        } else {
          hasDiscrepancy = totalDifference > 0.01; // 1 cent for small amounts
        }

        // Also check if individual fields don't match (even if totals match)
        final individualFieldMismatch = (titheDifference > 0.01 || offeringsDifference > 0.01)
            && totalDifference <= 0.01;

        // Check if missing reports could be causing the discrepancy
        final hasMissingReports = missingTreasurerReports > 0;

        if (hasDiscrepancy || individualFieldMismatch) {
          _churchesWithDiscrepancies++;
        }

        debugPrint('   🔍 District ${district.name}: Treasurer=\$${treasurerTotal.toStringAsFixed(2)} ($churchesWithTreasurerReports/$totalChurchesInDistrict churches), '
            'Borang B=\$${borangBTotal.toStringAsFixed(2)}, '
            'Diff=\$${totalDifference.toStringAsFixed(2)} (${discrepancyPercent.toStringAsFixed(2)}%)');

        if (hasMissingReports) {
          debugPrint('   ⚠️ WARNING: $missingTreasurerReports church${missingTreasurerReports > 1 ? 'es' : ''} in this district did NOT submit treasurer reports!');
        }

        // Add one entry per district (not per church)
        _churchDiscrepancies.add({
          'district': district,
          'totalChurchesInDistrict': totalChurchesInDistrict,
          'churchesWithTreasurerReports': churchesWithTreasurerReports,
          'missingTreasurerReports': missingTreasurerReports,
          'churchesInDistrict': churchesInDistrict,
          'churchesNotReported': churchesNotReported,
          'hasTreasurer': true,
          'hasBorangB': true,
          'treasurerTithe': treasurerTithe,
          'treasurerOfferings': treasurerOfferings,
          'treasurerTotal': treasurerTotal,
          'borangBTithe': borangBReport.tithe,
          'borangBOfferings': borangBReport.offerings,
          'borangBTotal': borangBTotal,
          'difference': totalDifference,
          'titheDifference': titheDifference,
          'offeringsDifference': offeringsDifference,
          'discrepancyPercent': discrepancyPercent,
          'hasDiscrepancy': hasDiscrepancy || individualFieldMismatch,
          'hasMissingReports': hasMissingReports,
          'status': (hasDiscrepancy || individualFieldMismatch)
              ? (individualFieldMismatch ? 'field_mismatch' : 'discrepancy')
              : 'match',
        });
      } else if (treasurerData != null) {
        // Only treasurer reports (no Borang B for this district)
        _churchesWithOnlyTreasurer += churchesWithTreasurerReports;

        final treasurerTithe = treasurerData['tithe'] ?? 0.0;
        final treasurerOfferings = treasurerData['offerings'] ?? 0.0;
        final treasurerTotal = treasurerTithe + treasurerOfferings;

        debugPrint('   ⚠️ District ${district.name}: Only Treasurer reports from $churchesWithTreasurerReports/$totalChurchesInDistrict churches (\$${treasurerTotal.toStringAsFixed(2)})');

        _churchDiscrepancies.add({
          'district': district,
          'totalChurchesInDistrict': totalChurchesInDistrict,
          'churchesWithTreasurerReports': churchesWithTreasurerReports,
          'missingTreasurerReports': missingTreasurerReports,
          'churchesInDistrict': churchesInDistrict,
          'churchesNotReported': churchesNotReported,
          'hasTreasurer': true,
          'hasBorangB': false,
          'treasurerTithe': treasurerTithe,
          'treasurerOfferings': treasurerOfferings,
          'treasurerTotal': treasurerTotal,
          'borangBTithe': 0.0,
          'borangBOfferings': 0.0,
          'borangBTotal': 0.0,
          'difference': treasurerTotal,
          'titheDifference': treasurerTithe,
          'offeringsDifference': treasurerOfferings,
          'discrepancyPercent': 0.0,
          'hasDiscrepancy': true,
          'hasMissingReports': missingTreasurerReports > 0,
          'status': 'missing_borangb',
        });
      } else if (borangBReport != null) {
        // Only Borang B report (no treasurer reports from churches in this district)
        _churchesWithOnlyBorangB++;
        final borangBTotal = borangBReport.tithe + borangBReport.offerings;

        debugPrint('   ⚠️ District ${district.name}: Only Borang B report (\$${borangBTotal.toStringAsFixed(2)}), 0/$totalChurchesInDistrict churches submitted treasurer reports');

        _churchDiscrepancies.add({
          'district': district,
          'totalChurchesInDistrict': totalChurchesInDistrict,
          'churchesWithTreasurerReports': 0,
          'missingTreasurerReports': totalChurchesInDistrict,
          'churchesInDistrict': churchesInDistrict,
          'churchesNotReported': churchesNotReported,
          'hasTreasurer': false,
          'hasBorangB': true,
          'treasurerTithe': 0.0,
          'treasurerOfferings': 0.0,
          'treasurerTotal': 0.0,
          'borangBTithe': borangBReport.tithe,
          'borangBOfferings': borangBReport.offerings,
          'borangBTotal': borangBTotal,
          'difference': borangBTotal,
          'titheDifference': borangBReport.tithe,
          'offeringsDifference': borangBReport.offerings,
          'discrepancyPercent': 0.0,
          'hasDiscrepancy': true,
          'hasMissingReports': true,
          'status': 'missing_treasurer',
        });
      }
    }

    // Sort by status priority first (discrepancies first), then by difference amount
    _churchDiscrepancies.sort((a, b) {
      // Priority order: discrepancy > field_mismatch > missing reports > match
      final statusPriority = {
        'discrepancy': 4,
        'field_mismatch': 3,
        'missing_borangb': 2,
        'missing_treasurer': 1,
        'match': 0,
      };

      final aPriority = statusPriority[a['status']] ?? 0;
      final bPriority = statusPriority[b['status']] ?? 0;

      if (aPriority != bPriority) {
        return bPriority.compareTo(aPriority);
      }

      // Within same priority, sort by difference amount
      return (b['difference'] as double).compareTo(a['difference'] as double);
    });

    debugPrint('📊 Discrepancy Analysis Complete:');
    debugPrint('   - Districts with both reports: ${_churchDiscrepancies.where((d) => d['hasTreasurer'] == true && d['hasBorangB'] == true).length}');
    debugPrint('   - Districts with only treasurer: ${_churchDiscrepancies.where((d) => d['status'] == 'missing_borangb').length}');
    debugPrint('   - Districts with only Borang B: ${_churchDiscrepancies.where((d) => d['status'] == 'missing_treasurer').length}');
    debugPrint('   - Districts with discrepancies: $_churchesWithDiscrepancies');
    debugPrint('   - Total entries in discrepancy list: ${_churchDiscrepancies.length}');
  }

  /// Fetch financial reports for the selected district for the selected month.
  Future<List<FinancialReport>> _getDistrictFinancialReports() async {
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    final raw = await Future.wait([
      _financialService.getReportsByMonth(_selectedMonth, districtId: _selectedDistrictId!),
      ..._allChurches.where((church) => church.districtId == _selectedDistrictId).map((church) => _financialService.getReportsByChurch(church.id)),
    ]);
    final reports = _prepareCollections(raw.expand((items) => items)).where((report) => report.month.year == _selectedMonth.year && report.month.month == _selectedMonth.month).toList();

    if (reports.isNotEmpty) return reports;

    if (user?.userRole == UserRole.districtPastor && user?.uid != null) {
      debugPrint('📋 Financial: districtId query returned 0, trying submittedBy fallback');
      final fallback = await _financialService.getReportsBySubmitterAndMonth(
          user!.uid, _selectedMonth);
      if (fallback.isNotEmpty) {
        debugPrint('📋 Financial fallback: found ${fallback.length} reports by submittedBy');
        return fallback;
      }
    }
    return reports;
  }

  /// Fetch Borang B reports for the selected district for the selected month.
  Future<List<BorangBData>> _getDistrictBorangBReports() async {
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    final reports = await _borangBService.getReportsByDistrictAndMonth(
        _selectedDistrictId!, _selectedMonth.year, _selectedMonth.month);

    if (reports.isNotEmpty) return reports;

    if (user?.userRole == UserRole.districtPastor) {
      final fallback = await _borangBService
          .getReportByUserAndMonth(
              user!.uid, _selectedMonth.year, _selectedMonth.month)
          .then((r) => r != null ? [r] : <BorangBData>[]);
      if (fallback.isNotEmpty) {
        debugPrint('📋 Borang B: districtId query returned 0, fell back to userId — found ${fallback.length} reports');
        return fallback;
      }
    }
    return [];
  }

  Future<void> _loadDistrictLevelData() async {
    if (_selectedDistrictId == null && _allDistricts.isNotEmpty) {
      _selectedDistrictId = _allDistricts.first.id;
    }

    if (_selectedDistrictId == null) return;

    // Capture user before any await to avoid BuildContext-across-async-gap.
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    debugPrint('📊 Loading district level data for: $_selectedDistrictId');

    final churches =
        _allChurches.where((c) => c.districtId == _selectedDistrictId).toList();

    _totalDistricts = 1;
    _totalChurches = churches.length;
    _totalMembers =
        churches.fold<int>(0, (sum, c) => sum + (c.memberCount ?? 0));
    _totalStaff = 0;

    // --- Monthly data: Treasurer + Borang B (used for Comparison + Ministry Stats) ---
    final List<FinancialReport> treasurerReports;
    final List<BorangBData> borangBReports;
    try {
      final results = await Future.wait([
        _getDistrictFinancialReports(),
        _getDistrictBorangBReports(),
      ]);
      treasurerReports = results[0] as List<FinancialReport>;
      borangBReports = results[1] as List<BorangBData>;
    } catch (e) {
      debugPrint('⚠️ Could not load district monthly reports: $e');
      return;
    }

    // Count churches that reported (used in Reporting Status section)
    final Set<String> churchesWithReports = {};
    for (var r in treasurerReports) {
      if (r.churchId.isNotEmpty) churchesWithReports.add(r.churchId);
    }
    for (var r in borangBReports) {
      if (r.churchId != null && r.churchId!.isNotEmpty) {
        churchesWithReports.add(r.churchId!);
      }
    }
    _churchesWithReports = churchesWithReports.length;
    debugPrint('📊 District monthly: Treasurer=${treasurerReports.length}, Borang B=${borangBReports.length}, Unique churches=$_churchesWithReports');

    try {
      // Monthly Borang B aggregates (for Financial Comparison + Ministry Stats)
      final borangBTithe = borangBReports.fold<double>(0.0, (s, r) => s + r.tithe);
      final borangBOfferings = borangBReports.fold<double>(0.0, (s, r) => s + r.offerings);
      _borangBFinancialData = {
        'tithe': borangBTithe,
        'offerings': borangBOfferings,
        'total': borangBTithe + borangBOfferings,
      };
      _totalBorangBReports = borangBReports.length;

      // Borang B ministry statistics (monthly)
      _totalBaptisms = borangBReports.fold<int>(0, (s, r) => s + r.baptisms);
      _totalProfessions = borangBReports.fold<int>(0, (s, r) => s + r.professionOfFaith);
      _totalVisitations = borangBReports.fold<int>(0, (s, r) => s + r.totalVisitations);
      _totalLiterature = borangBReports.fold<int>(0, (s, r) => s + r.totalLiterature);
      _totalSabbathServices = borangBReports.fold<int>(0, (s, r) => s + r.sabbathServices);
      _totalBibleStudies = borangBReports.fold<int>(0, (s, r) => s + r.bibleStudies);
      _totalPrayerMeetings = borangBReports.fold<int>(0, (s, r) => s + r.prayerMeetings);
      _totalEvangelisticMeetings = borangBReports.fold<int>(0, (s, r) => s + r.evangelisticMeetings);
      _totalWeddings = borangBReports.fold<int>(0, (s, r) => s + r.weddings);
      _totalFunerals = borangBReports.fold<int>(0, (s, r) => s + r.funerals);
      _totalDedications = borangBReports.fold<int>(0, (s, r) => s + r.dedications);
      _totalMembersBeginning = borangBReports.fold<int>(0, (s, r) => s + r.membersBeginning);
      _totalMembersEnd = borangBReports.fold<int>(0, (s, r) => s + r.membersEnd);
      _totalHomeVisitations = borangBReports.fold<int>(0, (s, r) => s + r.homeVisitations);
      _totalHospitalVisitations = borangBReports.fold<int>(0, (s, r) => s + r.hospitalVisitations);
      _totalPrisonVisitations = borangBReports.fold<int>(0, (s, r) => s + r.prisonVisitations);

      // Borang B status card: check if district pastor submitted for selected month
      if (user?.userRole == UserRole.districtPastor) {
        _districtPastorBorangB = borangBReports.cast<BorangBData?>().firstWhere(
          (r) =>
              r!.month.year == _selectedMonth.year &&
              r.month.month == _selectedMonth.month,
          orElse: () => null,
        );
      }

      // Monthly Treasurer aggregates (for Financial Comparison)
      double trTithe = 0, trOfferings = 0, trSpecial = 0;
      for (final r in _prepareCollections(treasurerReports)) {
        trTithe += r.tithe;
        trOfferings += r.offerings;
        trSpecial += r.specialOfferings;
      }
      _financialData = {
        'tithe': trTithe,
        'offerings': trOfferings,
        'specialOfferings': trSpecial,
        'custom': collectionTotals(_prepareCollections(treasurerReports))['custom']!,
        'total': collectionTotals(_prepareCollections(treasurerReports))['total']!,
      };
      debugPrint('✅ DISTRICT Monthly Treasurer (comparison): Tithe=${trTithe.toStringAsFixed(2)}, Total=${(trTithe + trOfferings + trSpecial).toStringAsFixed(2)}');
      debugPrint('✅ DISTRICT Monthly Borang B (comparison): Tithe=${borangBTithe.toStringAsFixed(2)}, Total=${(borangBTithe + borangBOfferings).toStringAsFixed(2)}');
    } catch (e) {
      debugPrint('⚠️ Error aggregating district monthly data: $e');
      _financialData = {'tithe': 0.0, 'offerings': 0.0, 'specialOfferings': 0.0, 'total': 0.0};
      _borangBFinancialData = {'tithe': 0.0, 'offerings': 0.0, 'total': 0.0};
      _totalBorangBReports = 0;
      _totalBaptisms = 0; _totalProfessions = 0; _totalVisitations = 0;
      _totalLiterature = 0; _totalSabbathServices = 0; _totalBibleStudies = 0;
      _totalPrayerMeetings = 0; _totalEvangelisticMeetings = 0;
      _totalWeddings = 0; _totalFunerals = 0; _totalDedications = 0;
      _totalMembersBeginning = 0; _totalMembersEnd = 0;
      _totalHomeVisitations = 0; _totalHospitalVisitations = 0; _totalPrisonVisitations = 0;
    }

    // --- YTD Treasurer data (Jan–selected month) for Financial Summary ---
    try {
      final ytdStart = DateTime(_selectedMonth.year, 1, 1);
      final ytdEnd = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0, 23, 59, 59);
      List<FinancialReport> ytdReports = await _financialService.getReportsByDateRange(
          ytdStart, ytdEnd, districtId: _selectedDistrictId!);
      final churchCopies = await Future.wait(_allChurches.where((church) => church.districtId == _selectedDistrictId).map((church) => _financialService.getReportsByChurch(church.id)));
      ytdReports = _prepareCollections([...ytdReports, ...churchCopies.expand((items) => items)]).where((report) => report.month.year == _selectedMonth.year && report.month.month <= _selectedMonth.month).toList();

      if (ytdReports.isEmpty && user?.userRole == UserRole.districtPastor && user?.uid != null) {
        ytdReports = await _financialService.getReportsBySubmitterAndDateRange(
            user!.uid, ytdStart, ytdEnd);
        if (ytdReports.isNotEmpty) {
          debugPrint('📋 YTD Financial fallback: found ${ytdReports.length} reports by submittedBy');
        }
      }

      double ytdTithe = 0, ytdOfferings = 0, ytdSpecial = 0;
      for (final r in _prepareCollections(ytdReports)) {
        ytdTithe += r.tithe;
        ytdOfferings += r.offerings;
        ytdSpecial += r.specialOfferings;
      }
      _ytdFinancialData = {
        'tithe': ytdTithe,
        'offerings': ytdOfferings,
        'specialOfferings': ytdSpecial,
        'custom': collectionTotals(_prepareCollections(ytdReports))['custom']!,
        'total': collectionTotals(_prepareCollections(ytdReports))['total']!,
      };
      debugPrint('✅ DISTRICT YTD Treasurer (summary, Jan–${_selectedMonth.month}/${_selectedMonth.year}): Total=${(ytdTithe + ytdOfferings + ytdSpecial).toStringAsFixed(2)}');
    } catch (e) {
      debugPrint('⚠️ Could not load YTD financial data: $e');
      _ytdFinancialData = {'tithe': 0.0, 'offerings': 0.0, 'specialOfferings': 0.0, 'total': 0.0};
    }
  }

  Future<void> _loadChurchLevelData() async {
    if (_selectedChurchId == null && _allChurches.isNotEmpty) {
      _selectedChurchId = _allChurches.first.id;
    }

    if (_selectedChurchId == null) return;

    debugPrint('📊 Loading church level data for: $_selectedChurchId');

    final church = _allChurches.firstWhere((c) => c.id == _selectedChurchId);

    _totalDistricts = 0;
    _totalChurches = 1;
    _totalMembers = church.memberCount ?? 0;
    _totalStaff = 0;

    // Check if this church has reported
    final churchReports = _prepareCollections(await _financialService.getReportsByChurch(_selectedChurchId!)).where((report) => report.month.year == _selectedMonth.year && report.month.month == _selectedMonth.month).toList();
    final report = churchReports.isEmpty ? null : churchReports.first;
    _churchesWithReports = report != null ? 1 : 0;

    // Monthly data → Financial Comparison
    if (report != null) {
      _financialData = {
        'tithe': report.tithe,
        'offerings': report.offerings,
        'specialOfferings': report.specialOfferings,
        'total': report.totalFinancial,
      };
      debugPrint('✅ CHURCH Level - Monthly data: Total=${report.totalFinancial.toStringAsFixed(2)}');
    } else {
      _financialData = {'tithe': 0.0, 'offerings': 0.0, 'specialOfferings': 0.0, 'total': 0.0};
      debugPrint('⚠️ CHURCH Level - No monthly report found for this church');
    }

    // YTD data (Jan–selected month) → Financial Summary
    try {
      final allReports = await _financialService.getReportsByChurch(_selectedChurchId!);
      final ytdReports = allReports.where((r) =>
          r.month.year == _selectedMonth.year &&
          r.month.month <= _selectedMonth.month).toList();

      double ytdTithe = 0, ytdOfferings = 0, ytdSpecial = 0;
      for (final r in _prepareCollections(ytdReports)) {
        ytdTithe += r.tithe;
        ytdOfferings += r.offerings;
        ytdSpecial += r.specialOfferings;
      }
      _ytdFinancialData = {
        'tithe': ytdTithe,
        'offerings': ytdOfferings,
        'specialOfferings': ytdSpecial,
        'custom': collectionTotals(_prepareCollections(ytdReports))['custom']!,
        'total': collectionTotals(_prepareCollections(ytdReports))['total']!,
      };
      debugPrint('✅ CHURCH YTD (Jan–${_selectedMonth.month}/${_selectedMonth.year}): Total=${(ytdTithe + ytdOfferings + ytdSpecial).toStringAsFixed(2)}');
    } catch (e) {
      debugPrint('⚠️ Could not load church YTD data: $e');
      _ytdFinancialData = {'tithe': 0.0, 'offerings': 0.0, 'specialOfferings': 0.0, 'total': 0.0};
    }
  }

  List<District> _dedupeDistricts(List<District> districts) {
    final seen = <String>{};
    final unique = <District>[];
    for (final district in districts) {
      final id = district.id;
      if (id.isEmpty) continue;
      if (seen.add(id)) {
        unique.add(district);
      }
    }
    return unique;
  }

  List<Church> _dedupeChurches(List<Church> churches) {
    final seen = <String>{};
    final unique = <Church>[];
    for (final church in churches) {
      final id = church.id;
      if (id.isEmpty) continue;
      if (seen.add(id)) {
        unique.add(church);
      }
    }
    return unique;
  }

  void _ensureValidSelections(UserModel? user) {
    final originalDistrictCount = _allDistricts.length;
    _allDistricts = _dedupeDistricts(_allDistricts);
    if (_allDistricts.length != originalDistrictCount) {
      debugPrint(
          '🧹 Removed ${originalDistrictCount - _allDistricts.length} duplicate districts');
    }

    final originalChurchCount = _allChurches.length;
    _allChurches = _dedupeChurches(_allChurches);
    if (_allChurches.length != originalChurchCount) {
      debugPrint(
          '🧹 Removed ${originalChurchCount - _allChurches.length} duplicate churches');
    }

    if (_selectedDistrictId != null &&
        !_allDistricts.any((district) => district.id == _selectedDistrictId)) {
      debugPrint(
          'ℹ️ Resetting selected district (prev: $_selectedDistrictId) because it is no longer available');
      _selectedDistrictId = null;
    }

    if (_selectedDistrictId == null && _allDistricts.isNotEmpty) {
      final userDistrictId = user?.district;
      if (userDistrictId != null &&
          userDistrictId.isNotEmpty &&
          _allDistricts.any((district) => district.id == userDistrictId)) {
        _selectedDistrictId = userDistrictId;
      } else {
        _selectedDistrictId = _allDistricts.first.id;
      }
    }

    if (_selectedChurchId != null &&
        !_allChurches.any((church) => church.id == _selectedChurchId)) {
      debugPrint(
          'ℹ️ Resetting selected church (prev: $_selectedChurchId) because it is no longer available');
      _selectedChurchId = null;
    }

    if (_selectedChurchId == null && _allChurches.isNotEmpty) {
      final userChurchId = user?.churchId;
      if (userChurchId != null &&
          userChurchId.isNotEmpty &&
          _allChurches.any((church) => church.id == userChurchId)) {
        _selectedChurchId = userChurchId;
      } else {
        _selectedChurchId = _allChurches.first.id;
      }
    }
  }

  void _changeMonth(int delta) {
    _selectedMonth = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + delta,
    );
    if (_financialSub != null) {
      // Streams are active — re-filter from cache, no Firestore query needed
      _aggregateFromCache();
    } else {
      setState(() => _dataLoaded = false);
      _loadMissionData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.user;

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!authProvider.isAuthenticated) {
      return Scaffold(
        body: _buildLoginPrompt(),
      );
    }

    if (user?.mission == null) {
      return Scaffold(
        body: _buildNoMissionAssigned(),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: WebWrapper(
        child: RefreshIndicator(
        onRefresh: _loadMissionData,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildModernAppBar(user!),
            if (user.isSuperAdmin) _buildMissionSelector(),
            _buildViewSelector(user),
            _buildMonthSelectorSliver(),
            if (_viewLevel == ViewLevel.district ||
                _viewLevel == ViewLevel.church)
              _buildFilterSelector(),
            SliverToBoxAdapter(
              child: Column(
                children: [
                  if (user.userRole == UserRole.districtPastor &&
                      _viewLevel == ViewLevel.district)
                    _buildBorangBStatusCard(),
                  if (user.userRole == UserRole.districtPastor &&
                      _viewLevel == ViewLevel.district)
                    _buildChurchLedgerDistrictSummaryCard(),
                  if (_collectionReviewCount > 0 || _financeUnavailable)
                    Padding(padding: const EdgeInsets.all(16), child: Text(_financeUnavailable ? 'Finance data unavailable or incomplete. Refresh before relying on totals.' : 'Assignment review required: $_collectionReviewCount collection report(s) excluded.')),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('One report per church/month: approved, submitted, then draft. Draft-only amounts are provisional.')),
                  _buildFinancialSummary(),
                  if (_canViewBorangBComparison(user)) ...[
                    _buildFinancialComparison(),
                    _buildBorangBStats(),
                  ],
                  _buildOrganizationalStats(),
                  _buildReportingStatus(),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
      floatingActionButton: _buildFloatingActionMenu(user),
    );
  }

  Widget _buildLoginPrompt() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.login,
              size: 80,
              color: AppColors.primaryLight.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 20),
            const Text(
              'Login Required',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Please login to view your mission data',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pushNamed(context, AppConstants.routeWelcome);
              },
              icon: const Icon(Icons.login),
              label: const Text('Login Now'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoMissionAssigned() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.business_outlined,
              size: 80,
              color: AppColors.primaryLight.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 20),
            const Text(
              'No Mission Assigned',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'You are not currently assigned to a mission.\nPlease contact your administrator.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernAppBar(UserModel user) {
    return SliverAppBar(
      expandedHeight: 200,
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: AppColors.primaryLight,
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh, color: Colors.white),
          onPressed: _loadMissionData,
          tooltip: 'Refresh',
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.primaryLight,
                AppColors.primaryLight.withValues(alpha: 0.8),
                AppColors.primaryDark,
              ],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 60),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                        child: Icon(
                          user.userRole == UserRole.districtPastor
                              ? Icons.location_city
                              : Icons.business,
                          size: 36,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.userRole == UserRole.districtPastor
                                  ? 'District Overview'
                                  : 'Mission Overview',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user.userRole == UserRole.districtPastor
                                  ? (_allDistricts.isNotEmpty
                                      ? _allDistricts.first.name
                                      : (user.district ?? 'My District'))
                                  : _getMissionNameFromId(user.mission),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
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
        titlePadding: const EdgeInsets.only(left: 20, bottom: 16),
        title: Text(
          DateFormat('MMMM yyyy').format(_selectedMonth),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildViewSelector(UserModel user) {
    // Determine available views based on user role and assignments
    final bool isMissionAdmin =
        user.canManageMissions() || user.canManageDepartments();
    final bool isSuperAdmin = user.isSuperAdmin;
    final bool hasSpecificChurch =
        user.churchId != null && user.churchId!.isNotEmpty;
    final bool hasDistrict = user.district != null && user.district!.isNotEmpty;
    final bool isPastor = user.roleTitle != null &&
        (user.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'));

    // Regular users (not super admin or mission admin) can only see district and church views
    final bool canViewMission = isSuperAdmin || isMissionAdmin;
    // District view is available for all users who have district access or higher
    bool canViewDistrict = canViewMission ||
        hasDistrict ||
        hasSpecificChurch ||
        (!isSuperAdmin && !isMissionAdmin);
    // Church view is available for all users who have district or church access
    bool canViewChurch = canViewMission ||
        hasDistrict ||
        hasSpecificChurch ||
        (!isSuperAdmin && !isMissionAdmin);

    // Ensure at least one view is available - fallback to district view for basic users
    final bool hasAnyView = canViewMission || canViewDistrict || canViewChurch;
    if (!hasAnyView) {
      // If no views are available, enable district view as fallback
      canViewDistrict = true;
      canViewChurch = true;
    }

    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border(
            bottom: BorderSide(color: Theme.of(context).dividerColor, width: 1),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'View Level',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).textTheme.bodySmall?.color,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: SegmentedButton<ViewLevel>(
                segments: [
                  if (canViewMission)
                    const ButtonSegment<ViewLevel>(
                      value: ViewLevel.mission,
                      label: Text('Mission'),
                      icon: Icon(Icons.business, size: 18),
                    ),
                  if (canViewDistrict)
                    ButtonSegment<ViewLevel>(
                      value: ViewLevel.district,
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('District'),
                          if (hasSpecificChurch && isPastor)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Summary',
                                style: TextStyle(
                                  fontSize: 8,
                                  color: AppColors.primaryLight,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      icon: const Icon(Icons.location_city, size: 18),
                      tooltip: hasSpecificChurch && isPastor
                          ? 'View district summary for your assigned district'
                          : 'Select district to view',
                    ),
                  if (canViewChurch)
                    const ButtonSegment<ViewLevel>(
                      value: ViewLevel.church,
                      label: Text('Church'),
                      icon: Icon(Icons.church, size: 18),
                    ),
                ],
                selected: {_viewLevel},
                onSelectionChanged: (Set<ViewLevel> selected) {
                  setState(() {
                    _viewLevel = selected.first;
                    // Reset selections when changing view
                    if (_viewLevel == ViewLevel.mission) {
                      _selectedDistrictId = null;
                      _selectedChurchId = null;
                    } else if (_viewLevel == ViewLevel.district) {
                      _selectedChurchId = null;
                      // For regular users, auto-select their district
                      if (!canViewMission && user.district != null) {
                        _selectedDistrictId = user.district;
                      } else if (!canViewMission && hasSpecificChurch) {
                        // For pastors with church assignment, auto-select their church's district
                        final bool isPastor = user.roleTitle != null &&
                            (user.roleTitle!.contains('Pastor') ||
                                user.roleTitle!.contains('pastor'));
                        if (isPastor && _allDistricts.isNotEmpty) {
                          _selectedDistrictId = _allDistricts.first.id;
                          debugPrint(
                              '👨‍🏫 Auto-selected pastor district: ${_allDistricts.first.name} (${_allDistricts.first.id})');
                        }
                      }
                    } else if (_viewLevel == ViewLevel.church) {
                      // For users with specific church, auto-select their church
                      if (hasSpecificChurch) {
                        _selectedChurchId = user.churchId;
                        debugPrint(
                            '📍 Auto-selected specific church: ${user.churchId}');
                      } else if (hasDistrict && _allChurches.isNotEmpty) {
                        // For users with district access, auto-select the first church
                        _selectedChurchId = _allChurches.first.id;
                        debugPrint(
                            '📍 Auto-selected first church in district: ${_allChurches.first.id} (${_allChurches.first.churchName})');
                      } else {
                        _selectedChurchId = null;
                        debugPrint(
                            '⚠️ No church auto-selected for church view');
                      }
                    }
                  });
                  _refreshViewData();
                },
                style: ButtonStyle(
                  backgroundColor:
                      WidgetStateProperty.resolveWith<Color>((states) {
                    if (states.contains(WidgetState.selected)) {
                      return AppColors.primaryLight;
                    }
                    // Make unselected buttons more prominent to show they're selectable
                    return Colors.white;
                  }),
                  foregroundColor:
                      WidgetStateProperty.resolveWith<Color>((states) {
                    if (states.contains(WidgetState.selected)) {
                      return Colors.white;
                    }
                    return AppColors
                        .primaryLight; // Use primary color for unselected text to show it's selectable
                  }),
                  side: WidgetStateProperty.resolveWith<BorderSide>((states) {
                    if (states.contains(WidgetState.selected)) {
                      return BorderSide.none;
                    }
                    return BorderSide(
                        color: AppColors.primaryLight.withValues(alpha: 0.3),
                        width: 1);
                  }),
                  elevation: WidgetStateProperty.resolveWith<double>((states) {
                    if (states.contains(WidgetState.selected)) {
                      return 2.0;
                    }
                    return 0.0;
                  }),
                  shadowColor: WidgetStateProperty.resolveWith<Color>((states) {
                    if (states.contains(WidgetState.selected)) {
                      return AppColors.primaryLight.withValues(alpha: 0.3);
                    }
                    return Colors.transparent;
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterSelector() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    final bool isSuperAdmin = user?.isSuperAdmin ?? false;
    final bool isMissionAdmin = (user?.canManageMissions() ?? false) ||
        (user?.canManageDepartments() ?? false);
    final bool hasSpecificChurch =
        user?.churchId != null && user!.churchId!.isNotEmpty;
    final bool hasDistrict =
        user?.district != null && user!.district!.isNotEmpty;

    // Church dropdown should be enabled for:
    // - Super admins (can select any church)
    // - Mission admins (can select any church)
    // - District users without specific church (can select churches in their district)
    // - Pastors with church assignment (can select churches in their district)
    final bool isPastor = user?.roleTitle != null &&
        (user!.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'));
    final bool canSelectChurch = isSuperAdmin ||
        isMissionAdmin ||
        (hasDistrict && !hasSpecificChurch) ||
        (hasSpecificChurch && isPastor);

    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.primaryLight.withValues(alpha: 0.05),
          border: Border(
            bottom: BorderSide(color: Theme.of(context).dividerColor, width: 1),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_viewLevel == ViewLevel.district) ...[
              // District pastors have a fixed district — show a label chip instead
              // of a disabled dropdown that clutters the UI.
              if (user?.userRole == UserRole.districtPastor) ...[
                Row(
                  children: [
                    Icon(Icons.location_city,
                        size: 18, color: AppColors.primaryLight),
                    const SizedBox(width: 8),
                    Chip(
                      label: Text(
                        _allDistricts.isNotEmpty
                            ? '${_allDistricts.first.name} (${_allDistricts.first.code})'
                            : (user?.district ?? 'My District'),
                        style: TextStyle(
                          color: AppColors.primaryLight,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor:
                          AppColors.primaryLight.withValues(alpha: 0.1),
                      side: BorderSide(
                          color: AppColors.primaryLight.withValues(alpha: 0.3)),
                    ),
                  ],
                ),
              ] else ...[
              Text(
                'Select District',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: () {
                        final districtIdSet = <String>{};
                        final districts = <District>[];
                        for (final district in _allDistricts) {
                          final id = district.id.trim();
                          if (id.isEmpty) continue;
                          if (districtIdSet.add(id)) {
                            districts.add(district);
                          }
                        }

                        if (districts.length != _allDistricts.length) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            setState(() {
                              _allDistricts = districts;
                            });
                          });
                        }

                        if (_selectedDistrictId != null &&
                            !districtIdSet.contains(_selectedDistrictId)) {
                          final fallbackId =
                              districts.isNotEmpty ? districts.first.id : null;
                          if (fallbackId != _selectedDistrictId) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted) return;
                              setState(() {
                                _selectedDistrictId = fallbackId;
                              });
                              if (fallbackId != null) {
                                _refreshViewData();
                              }
                            });
                          }
                          return fallbackId;
                        }

                        return _selectedDistrictId;
                      }(),
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        prefixIcon: Icon(Icons.location_city,
                            color: AppColors.primaryLight),
                      ),
                      items: () {
                        final districtIdSet = <String>{};
                        final items = <DropdownMenuItem<String>>[];
                        for (final district in _allDistricts) {
                          final id = district.id.trim();
                          if (id.isEmpty) continue;
                          if (districtIdSet.add(id)) {
                            items.add(
                              DropdownMenuItem(
                                value: id,
                                child: Text(
                                  '${district.name} (${district.code})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            );
                          }
                        }
                        return items;
                      }(),
                      onChanged: isSuperAdmin || isMissionAdmin
                          ? (value) {
                              setState(() {
                                _selectedDistrictId = value;
                              });
                              _refreshViewData();
                            }
                          : null, // Disable for regular users
                      disabledHint: _allDistricts.isNotEmpty
                          ? Text(
                              '${_allDistricts.first.name} (${_allDistricts.first.code})',
                              overflow: TextOverflow.ellipsis,
                            )
                          : const Text('No district assigned'),
                    ),
                  ),
                ],
              ),
            ], // end else (non-district-pastor dropdown)
            ],
            if (_viewLevel == ViewLevel.church) ...[
              Text(
                'Select Church',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedChurchId != null &&
                              _allChurches.any((c) => c.id == _selectedChurchId)
                          ? _selectedChurchId
                          : (_allChurches.isNotEmpty
                              ? _allChurches.first.id
                              : null),
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        prefixIcon:
                            Icon(Icons.church, color: AppColors.primaryLight),
                      ),
                      items: _allChurches.map((church) {
                        final district = _allDistricts.firstWhere(
                          (d) => d.id == church.districtId,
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
                        return DropdownMenuItem(
                          value: church.id,
                          child: Text(
                            '${church.churchName} (${district.name})',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        );
                      }).toList(),
                      onChanged: canSelectChurch
                          ? (value) {
                              setState(() {
                                _selectedChurchId = value;
                              });
                              _refreshViewData();
                            }
                          : null, // Disable only for non-pastor users with specific church assignment
                      disabledHint: (hasSpecificChurch && !isPastor) &&
                              _allChurches.isNotEmpty
                          ? Text(
                              '${_allChurches.first.churchName} (${_allDistricts.isNotEmpty ? _allDistricts.first.name : "Unknown"})',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            )
                          : (_allChurches.isNotEmpty
                              ? Text(
                                  'Select a church (${_allChurches.length} available)',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                )
                              : const Text('No churches available')),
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

  Widget _buildMonthSelectorSliver() {
    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).shadowColor.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filled(
              icon: const Icon(Icons.chevron_left, size: 20),
              onPressed: () => _changeMonth(-1),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primaryLight.withValues(alpha: 0.1),
                foregroundColor: AppColors.primaryLight,
              ),
            ),
            Column(
              children: [
                Text(
                  DateFormat('MMMM yyyy').format(_selectedMonth),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Reporting Period',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
              ],
            ),
            IconButton.filled(
              icon: const Icon(Icons.chevron_right, size: 20),
              onPressed: () => _changeMonth(1),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primaryLight.withValues(alpha: 0.1),
                foregroundColor: AppColors.primaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinancialSummary() {
    final totalTithe = _ytdFinancialData['tithe'] ?? 0.0;
    final totalOfferings = _ytdFinancialData['offerings'] ?? 0.0;
    final totalSpecial = (_ytdFinancialData['specialOfferings'] ?? 0.0) + (_ytdFinancialData['custom'] ?? 0.0);
    final grandTotal = _ytdFinancialData['total'] ?? 0.0;
    final ytdLabel = 'Jan – ${DateFormat('MMM yyyy').format(_selectedMonth)}';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet, color: AppColors.primaryLight),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Financial Summary',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Year to Date • $ytdLabel',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Grand Total Card - Prominent
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primaryLight,
                  AppColors.primaryDark,
                ],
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.account_balance,
                      color: Colors.white.withValues(alpha: 0.9),
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Total Collection',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'RM ${NumberFormat('#,##0.00').format(grandTotal)}',
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  ytdLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white60,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Breakdown Cards
          Row(
            children: [
              Expanded(
                child: _buildModernFinancialCard(
                  'Tithe',
                  totalTithe,
                  Icons.volunteer_activism,
                  Colors.green,
                  grandTotal > 0 ? (totalTithe / grandTotal * 100) : 0,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildModernFinancialCard(
                  'Offerings',
                  totalOfferings,
                  Icons.card_giftcard,
                  Colors.blue,
                  grandTotal > 0 ? (totalOfferings / grandTotal * 100) : 0,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildModernFinancialCard(
                  'Special & Custom',
                  totalSpecial,
                  Icons.stars,
                  Colors.orange,
                  grandTotal > 0 ? (totalSpecial / grandTotal * 100) : 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModernFinancialCard(
    String label,
    double amount,
    IconData icon,
    Color color,
    double percentage,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'RM ${NumberFormat('#,##0').format(amount)}',
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${percentage.toStringAsFixed(1)}%',
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinancialCard(
      String label, double amount, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: Theme.of(context).textTheme.bodySmall?.color,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'RM ${NumberFormat('#,##0.00').format(amount)}',
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrganizationalStats() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, color: AppColors.primaryLight),
              const SizedBox(width: 8),
              const Text(
                'Organization Overview',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  'Districts',
                  _totalDistricts.toString(),
                  Icons.location_city,
                  Colors.indigo,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildStatCard(
                  'Churches',
                  _totalChurches.toString(),
                  Icons.church,
                  Colors.teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  'Staff',
                  _totalStaff.toString(),
                  Icons.people,
                  Colors.deepPurple,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildStatCard(
                  'Members',
                  NumberFormat('#,###').format(_totalMembers),
                  Icons.groups,
                  Colors.pink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
      String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, color.withValues(alpha: 0.7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 32),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportingStatus() {
    final reportingPercentage = _totalChurches > 0
        ? (_churchesWithReports / _totalChurches * 100).toInt()
        : 0;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assessment, color: AppColors.primaryLight),
              const SizedBox(width: 8),
              const Text(
                'Reporting Status',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).dividerColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Churches Reported',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '$_churchesWithReports / $_totalChurches',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _totalChurches > 0
                        ? _churchesWithReports / _totalChurches
                        : 0,
                    minHeight: 12,
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      reportingPercentage >= 80
                          ? Colors.green
                          : reportingPercentage >= 50
                              ? Colors.orange
                              : Colors.red,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$reportingPercentage% Complete',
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
    );
  }

  Widget _buildFinancialComparison() {
    final treasurerTithe = _financialData['tithe'] ?? 0.0;
    final treasurerOfferings = _financialData['offerings'] ?? 0.0;
    final treasurerTotal = treasurerTithe + treasurerOfferings;

    final borangBTithe = _borangBFinancialData['tithe'] ?? 0.0;
    final borangBOfferings = _borangBFinancialData['offerings'] ?? 0.0;
    final borangBTotal = _borangBFinancialData['total'] ?? 0.0;

    // Use like-for-like amounts, one denominator and the reconciliation tolerance.
    final titheDiscrepancy = collectionDifferencePercent(treasurerTithe, borangBTithe);
    final offeringsDiscrepancy = collectionDifferencePercent(treasurerOfferings, borangBOfferings);
    final totalDiscrepancy = collectionDifferencePercent(treasurerTotal, borangBTotal);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.compare_arrows, color: AppColors.primaryLight),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'Financial Comparison',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _showDetailedDiscrepancyReport,
                icon: const Icon(Icons.assignment, size: 18),
                label: const Text('Details'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLight,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Treasurer Reports vs Borang B — ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
          const SizedBox(height: 12),
          // Summary statistics
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .primaryContainer
                  .withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryStat(
                  'Both Reports',
                  _churchesWithBothReports.toString(),
                  Icons.check_circle,
                  Colors.green,
                ),
                _buildSummaryStat(
                  'Only Treasurer',
                  _churchesWithOnlyTreasurer.toString(),
                  Icons.warning,
                  Colors.orange,
                ),
                _buildSummaryStat(
                  'Only Borang B',
                  _churchesWithOnlyBorangB.toString(),
                  Icons.warning,
                  Colors.orange,
                ),
                _buildSummaryStat(
                  'Discrepancies',
                  _churchesWithDiscrepancies.toString(),
                  Icons.error,
                  Colors.red,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildComparisonCard(
              'Tithe', treasurerTithe, borangBTithe, titheDiscrepancy),
          const SizedBox(height: 12),
          _buildComparisonCard('Offerings', treasurerOfferings,
              borangBOfferings, offeringsDiscrepancy),
          const SizedBox(height: 12),
          _buildComparisonCard(
              'Total', treasurerTotal, borangBTotal, totalDiscrepancy),
        ],
      ),
    );
  }

  Widget _buildSummaryStat(
      String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).textTheme.bodyMedium?.color,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildComparisonCard(String label, double treasurerAmount,
      double borangBAmount, double discrepancyPercent) {
    final difference = treasurerAmount - borangBAmount;
    final isMatch =
        collectionAmountsMatch(treasurerAmount, borangBAmount);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isMatch
            ? Colors.green.withValues(alpha: 0.1)
            : Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMatch
              ? Colors.green.withValues(alpha: 0.3)
              : Colors.orange.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isMatch ? Colors.green : Colors.orange,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isMatch
                      ? 'MATCH'
                      : '${discrepancyPercent.toStringAsFixed(1)}% DIFF',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Treasurer',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'RM ${NumberFormat('#,##0.00').format(treasurerAmount)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isMatch ? Icons.check_circle : Icons.warning,
                color: isMatch ? Colors.green : Colors.orange,
                size: 24,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Borang B',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'RM ${NumberFormat('#,##0.00').format(borangBAmount)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isMatch) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    difference > 0 ? Icons.arrow_upward : Icons.arrow_downward,
                    size: 16,
                    color: difference > 0 ? Colors.red : Colors.blue,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Difference: RM ${NumberFormat('#,##0.00').format(difference.abs())}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: difference > 0 ? Colors.red : Colors.blue,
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

  /// District-level church ledger summary — the only place in this screen
  /// that reads ChurchLedgerService. Deliberately NOT routed through
  /// _cachedFinancialReports/_aggregateFromCache/_prepareCollections (the
  /// shared pipeline every role, including mission staff drilling into
  /// ViewLevel.district, reads from): this card has its own independent
  /// fetch so mission-level visibility is structurally impossible here,
  /// not merely filtered out downstream. ChurchLedgerService itself also
  /// has no mission-level aggregate method to call even by mistake.
  Widget _buildChurchLedgerDistrictSummaryCard() {
    final districtId = _selectedDistrictId;
    if (districtId == null || districtId.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: FutureBuilder<Map<String, double>>(
        future: ChurchLedgerService.instance
            .getLedgerAggregateByDistrict(districtId, _selectedMonth),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          final data = snapshot.data;
          if (snapshot.hasError || data == null) {
            return const SizedBox.shrink();
          }
          final income = data['totalIncome'] ?? 0;
          final expense = data['totalExpense'] ?? 0;
          final net = data['net'] ?? 0;
          final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColorUtils.AppColors.primaryLight.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: AppColorUtils.AppColors.primaryLight.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.menu_book,
                        color: AppColorUtils.AppColors.primaryLight, size: 22),
                    const SizedBox(width: 10),
                    Text(
                      'Church Ledgers — $monthLabel',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColorUtils.AppColors.primaryLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _ledgerMiniStat('Income', income, Colors.green)),
                    Expanded(child: _ledgerMiniStat('Expense', expense, Colors.red)),
                    Expanded(
                        child: _ledgerMiniStat(
                            'Net', net, AppColorUtils.AppColors.primaryLight)),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _ledgerMiniStat(String label, double value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 2),
        Text(
          'RM ${value.toStringAsFixed(2)}',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  Widget _buildBorangBStatusCard() {
    final submitted = _districtPastorBorangB != null;
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);
    final color = submitted ? Colors.green : Colors.amber.shade700;
    final bgColor = submitted
        ? Colors.green.withValues(alpha: 0.08)
        : Colors.amber.withValues(alpha: 0.08);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(
              submitted ? Icons.check_circle : Icons.warning_amber_rounded,
              color: color,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    submitted
                        ? 'Borang B Submitted'
                        : 'Borang B Not Submitted',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    submitted
                        ? 'Report for $monthLabel is complete.'
                        : 'No report submitted for $monthLabel yet.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BorangBScreen()),
                );
                // Refresh after returning in case they submitted
                if (mounted) {
                  setState(() => _dataLoaded = false);
                  _loadMissionData();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                submitted ? 'View' : 'Submit',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBorangBStats() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Icon(Icons.assessment,
                  color: Theme.of(context).colorScheme.primary, size: 28),
              const SizedBox(width: 12),
              const Text(
                'Ministry Activities Summary',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Based on $_totalBorangBReports Borang B reports submitted',
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
          const SizedBox(height: 16),

          // Soul Winning Section
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.green.shade400, Colors.green.shade600],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.green.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.people, color: Colors.white, size: 24),
                    const SizedBox(width: 12),
                    const Text(
                      'Soul Winning',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildBorangBStatCard(
                        'Baptisms',
                        _totalBaptisms,
                        Icons.water_drop,
                        Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildBorangBStatCard(
                        'Professions',
                        _totalProfessions,
                        Icons.favorite,
                        Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Membership Movement
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: Colors.indigo.withValues(alpha: 0.3)),
              boxShadow: [
                BoxShadow(
                  color: Theme.of(context).shadowColor.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.groups, color: Colors.indigo, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Membership Movement',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniStatCard(
                        'Beginning',
                        _totalMembersBeginning,
                        Icons.person_outline,
                        Colors.indigo,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMiniStatCard(
                        'End of Month',
                        _totalMembersEnd,
                        Icons.person,
                        Colors.indigo,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMiniStatCard(
                        'Net Change',
                        _totalMembersEnd - _totalMembersBeginning,
                        (_totalMembersEnd - _totalMembersBeginning) >= 0
                            ? Icons.trending_up
                            : Icons.trending_down,
                        (_totalMembersEnd - _totalMembersBeginning) >= 0
                            ? Colors.green
                            : Colors.red,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Ministry Activities Grid
          Row(
            children: [
              Expanded(
                child: _buildMiniStatCard(
                  'Sabbath Services',
                  _totalSabbathServices,
                  Icons.church,
                  Colors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniStatCard(
                  'Bible Studies',
                  _totalBibleStudies,
                  Icons.menu_book,
                  Colors.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMiniStatCard(
                  'Prayer Meetings',
                  _totalPrayerMeetings,
                  Icons.volunteer_activism,
                  Colors.pink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniStatCard(
                  'Evangelistic Mtgs',
                  _totalEvangelisticMeetings,
                  Icons.record_voice_over,
                  Colors.deepOrange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMiniStatCard(
                  'Home Visits',
                  _totalHomeVisitations,
                  Icons.home,
                  Colors.purple,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniStatCard(
                  'Hospital Visits',
                  _totalHospitalVisitations,
                  Icons.local_hospital,
                  Colors.purple,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniStatCard(
                  'Prison Visits',
                  _totalPrisonVisitations,
                  Icons.gavel,
                  Colors.purple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMiniStatCard(
                  'Literature',
                  _totalLiterature,
                  Icons.library_books,
                  Colors.teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Special Events
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: Colors.amber.withValues(alpha: 0.3)),
              boxShadow: [
                BoxShadow(
                  color: Theme.of(context).shadowColor.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.celebration, color: Colors.amber.shade700, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Special Events',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniStatCard(
                        'Weddings',
                        _totalWeddings,
                        Icons.favorite,
                        Colors.red,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMiniStatCard(
                        'Funerals',
                        _totalFunerals,
                        Icons.local_florist,
                        Colors.grey,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMiniStatCard(
                        'Dedications',
                        _totalDedications,
                        Icons.child_care,
                        Colors.amber.shade700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBorangBStatCard(
      String label, int value, IconData icon, Color textColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: textColor, size: 32),
          const SizedBox(height: 8),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: textColor.withValues(alpha: 0.9),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStatCard(
      String label, int value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildMissionSelector() {
    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .primaryContainer
              .withValues(alpha: 0.3),
          border: Border(
            bottom: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.3),
                width: 2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.admin_panel_settings,
                    color: Theme.of(context).colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Super Admin: Select Mission',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FutureBuilder<List<Mission>>(
              future: OptimizedDataService.instance.getMissions(),
              builder: (context, snapshot) {
                debugPrint(
                    '🔍 Mission Selector - ConnectionState: ${snapshot.connectionState}');
                debugPrint(
                    '🔍 Mission Selector - hasData: ${snapshot.hasData}');
                debugPrint(
                    '🔍 Mission Selector - hasError: ${snapshot.hasError}');
                if (snapshot.hasError) {
                  debugPrint('❌ Mission Selector Error: ${snapshot.error}');
                }
                if (snapshot.hasData) {
                  debugPrint(
                      '📋 Mission Selector - Found ${snapshot.data!.length} missions');
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Error loading missions: ${snapshot.error}',
                      style: const TextStyle(color: Colors.red),
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'No missions available',
                      style: TextStyle(color: Colors.orange),
                    ),
                  );
                }

                final missions = snapshot.data!;
                final authProvider =
                    Provider.of<AuthProvider>(context, listen: false);
                final user = authProvider.user;

                return DropdownButtonFormField<String>(
                  initialValue: _overrideMissionId ?? user?.mission,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Theme.of(context).cardColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.3)),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    prefixIcon:
                        Icon(Icons.business, color: AppColors.primaryLight),
                  ),
                  items: missions.map((mission) {
                    return DropdownMenuItem(
                      value: mission.id,
                      child: Text(
                        '${mission.name} (${mission.code})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _overrideMissionId = value;
                      // Reset view to mission level when changing missions
                      _viewLevel = ViewLevel.mission;
                      _selectedDistrictId = null;
                      _selectedChurchId = null;
                    });
                    _reloadMissionData();
                  },
                );
              },
            ),
            if (_overrideMissionId != null) ...[
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _overrideMissionId = null;
                  });
                  _reloadMissionData();
                },
                icon: const Icon(Icons.clear, size: 16),
                label: const Text('Reset to My Mission'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Helper method to check if user can manage financial reports
  bool _canManageFinancialReports(UserModel user) {
    // Super admins and mission admins can always manage reports
    if (user.isSuperAdmin || user.canManageMissions()) {
      return true;
    }

    // Pastors can manage reports for churches in their care
    if (user.roleTitle != null &&
        (user.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'))) {
      return true;
    }

    return false;
  }

  // Check if user can view Borang B comparison data
  // Only mission admin, director, officer, ministerial secretary, and super admin
  // District pastors cannot see this feature
  bool _canViewBorangBComparison(UserModel user) {
    if (user.isSuperAdmin) return true;
    if (user.canManageMissions()) return true;
    if (user.isDirector || user.isOfficer || user.isMinisterialSecretary) return true;
    // District pastors can see the Borang B comparison for their district
    if (user.userRole == UserRole.districtPastor) return true;
    return false;
  }

  // Helper method to get churches user can manage
  List<Church> _getManageableChurches(UserModel user) {
    if (user.isSuperAdmin || user.canManageMissions()) {
      // Admins can manage all churches in the mission
      return _allChurches;
    }

    if (user.roleTitle != null &&
        (user.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'))) {
      // Pastors can manage churches in their district
      if (user.churchId != null && user.churchId!.isNotEmpty) {
        final userChurch =
            _allChurches.where((c) => c.id == user.churchId).firstOrNull;
        if (userChurch != null) {
          return _allChurches
              .where((c) => c.districtId == userChurch.districtId)
              .toList();
        }
      }
    }

    return [];
  }

  Widget? _buildFloatingActionMenu(UserModel user) {
    // Only show for users who can manage financial reports
    if (!_canManageFinancialReports(user)) {
      return null;
    }

    return FloatingActionButton(
      heroTag: "my_mission_screen_fab",
      onPressed: () => _showFinancialReportActions(user),
      backgroundColor: AppColors.primaryLight,
      child: const Icon(Icons.account_balance_wallet, color: Colors.white),
    );
  }

  void _showFinancialReportActions(UserModel user) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Title
            Text(
              'Financial Report Management',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColorUtils.AppColors.primaryLight,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),

            // Action buttons
            _buildActionButton(
              icon: Icons.add_circle_outline,
              title: 'Add New Report',
              subtitle: 'Create a new financial report',
              onTap: () {
                Navigator.pop(context);
                _addNewFinancialReport(user);
              },
            ),
            const SizedBox(height: 12),

            _buildActionButton(
              icon: Icons.visibility_outlined,
              title: 'View Reports',
              subtitle: 'Browse existing financial reports',
              onTap: () {
                Navigator.pop(context);
                _viewFinancialReports(user);
              },
            ),
            const SizedBox(height: 12),

            _buildActionButton(
              icon: Icons.edit_outlined,
              title: 'Edit Reports',
              subtitle: 'Modify existing reports',
              onTap: () {
                Navigator.pop(context);
                _editFinancialReports(user);
              },
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color:
                    AppColorUtils.AppColors.primaryLight.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                color: AppColorUtils.AppColors.primaryLight,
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
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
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
    );
  }

  void _addNewFinancialReport(UserModel user) {
    final manageableChurches = _getManageableChurches(user);

    if (manageableChurches.isEmpty) {
      _showSnackBar('No churches available for creating reports',
          isError: true);
      return;
    }

    if (manageableChurches.length == 1) {
      // If only one church, directly create report for it
      _createReportForChurch(manageableChurches.first);
    } else {
      // Show church selector
      _showChurchSelector(
        manageableChurches,
        'Select Church for New Report',
        _createReportForChurch,
      );
    }
  }

  void _viewFinancialReports(UserModel user) {
    // Navigate to the financial reports management screen
    // This screen now handles role-based access and filtering
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const FinancialReportsScreen(),
      ),
    );
  }

  void _editFinancialReports(UserModel user) {
    // Navigate to the financial reports management screen
    // This screen now handles role-based access and filtering
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const FinancialReportsScreen(),
      ),
    );
  }

  void _showChurchSelector(
    List<Church> churches,
    String title,
    Function(Church) onChurchSelected,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Title
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColorUtils.AppColors.primaryLight,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),

            // Churches list
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.5,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: churches.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final church = churches[index];
                  final district = _allDistricts.firstWhere(
                    (d) => d.id == church.districtId,
                    orElse: () => District(
                      id: '',
                      name: 'Unknown District',
                      code: '',
                      regionId: '',
                      missionId: '',
                      createdBy: '',
                      createdAt: DateTime.now(),
                    ),
                  );

                  return InkWell(
                    onTap: () {
                      Navigator.pop(context);
                      onChurchSelected(church);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border:
                            Border.all(color: Theme.of(context).dividerColor),
                        borderRadius: BorderRadius.circular(8),
                      ),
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
                          Text(
                            'District: ${district.name}',
                            style: TextStyle(
                              fontSize: 14,
                              color:
                                  Theme.of(context).textTheme.bodySmall?.color,
                            ),
                          ),
                          if (church.memberCount != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Members: ${church.memberCount}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.color
                                    ?.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _createReportForChurch(Church church) {
    // Generate a unique ID for the report
    final reportId =
        '${church.id}_${_selectedMonth.year}_${_selectedMonth.month}';

    // Navigate to financial report form for creating new report
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FinancialReportForm(
          report: FinancialReport(
            id: reportId,
            churchId: church.id,
            districtId: church.districtId ?? '',
            regionId: church.regionId ?? '',
            missionId: _overrideMissionId ??
                Provider.of<AuthProvider>(context, listen: false)
                    .user
                    ?.mission ??
                '',
            month: DateTime(_selectedMonth.year, _selectedMonth.month, 1),
            year: _selectedMonth.year,
            tithe: 0,
            offerings: 0,
            specialOfferings: 0,
            submittedBy:
                Provider.of<AuthProvider>(context, listen: false).user?.uid ??
                    '',
            submittedAt: DateTime.now(),
            status: 'draft',
            createdAt: DateTime.now(),
          ),
          church: church,
          isNewReport: true,
        ),
      ),
    ).then((result) {
      if (result == true) {
        // Refresh data if report was saved
        _refreshViewData();
        _showSnackBar('Financial report created successfully');
      }
    });
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red : AppColorUtils.AppColors.primaryLight,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  void _showDetailedDiscrepancyReport() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        String discSearch = '';
        String discFilter = 'all'; // all, discrepancy, missing, match
        return StatefulBuilder(
          builder: (context, setModalState) => DraggableScrollableSheet(
            initialChildSize: 0.9,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: Column(
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Financial Discrepancy Report',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            softWrap: true,
                          ),
                          Text(
                            DateFormat('MMMM yyyy').format(_selectedMonth),
                            style: TextStyle(
                              fontSize: 14,
                              color:
                                  Theme.of(context).textTheme.bodySmall?.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 100),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.file_download),
                            onPressed: _exportDiscrepanciesToExcel,
                            tooltip: 'Export to Excel',
                            color: Theme.of(context).colorScheme.primary,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(maxWidth: 40),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(context),
                            padding: EdgeInsets.zero,
                            constraints: BoxConstraints(maxWidth: 40),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search by district...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: (value) =>
                      setModalState(() => discSearch = value),
                ),
              ),
              // Filter chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    for (final entry in <List<String>>[
                      ['all', 'All'],
                      ['discrepancy', 'Discrepancy'],
                      ['missing', 'Missing'],
                      ['match', 'Match'],
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(entry[1]),
                          selected: discFilter == entry[0],
                          onSelected: (_) =>
                              setModalState(() => discFilter = entry[0]),
                        ),
                      ),
                  ],
                ),
              ),
              // Church list
              Expanded(
                child: Builder(
                  builder: (context) {
                    final filteredList = _churchDiscrepancies.where((item) {
                      final district = item['district'] as District;
                      final status = item['status'] as String;
                      final matchesSearch = discSearch.isEmpty ||
                          district.name
                              .toLowerCase()
                              .contains(discSearch.toLowerCase());
                      final matchesFilter = discFilter == 'all' ||
                          (discFilter == 'discrepancy' &&
                              (status == 'discrepancy' ||
                                  status == 'field_mismatch')) ||
                          (discFilter == 'missing' &&
                              (status == 'missing_borangb' ||
                                  status == 'missing_treasurer')) ||
                          (discFilter == 'match' && status == 'match');
                      return matchesSearch && matchesFilter;
                    }).toList();
                    final isFiltered =
                        discSearch.isNotEmpty || discFilter != 'all';
                    return filteredList.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  isFiltered
                                      ? Icons.search_off
                                      : Icons.check_circle_outline,
                                  size: 64,
                                  color: isFiltered
                                      ? Colors.grey.shade400
                                      : Colors.green.shade300,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  isFiltered
                                      ? 'No results match your filter'
                                      : 'No discrepancies found',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.color,
                                  ),
                                ),
                              ],
                            ),
                          )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: filteredList.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = filteredList[index];
                          final district = item['district'] as District;
                          final totalChurches = item['totalChurchesInDistrict'] as int;
                          final churchesReported = item['churchesWithTreasurerReports'] as int;
                          final missingReports = item['missingTreasurerReports'] as int;
                          final hasMissingReports = item['hasMissingReports'] as bool;
                          final status = item['status'] as String;
                          final hasTreasurer = item['hasTreasurer'] as bool;
                          final hasBorangB = item['hasBorangB'] as bool;
                          final discrepancyPercent =
                              item['discrepancyPercent'] as double;
                          final difference = item['difference'] as double;

                          Color statusColor;
                          IconData statusIcon;
                          String statusText;

                          switch (status) {
                            case 'match':
                              statusColor = Colors.green;
                              statusIcon = Icons.check_circle;
                              statusText = 'MATCH';
                              break;
                            case 'discrepancy':
                              statusColor = Colors.orange;
                              statusIcon = Icons.warning;
                              statusText =
                                  '${discrepancyPercent.toStringAsFixed(1)}% DIFF';
                              break;
                            case 'field_mismatch':
                              statusColor = Colors.orange;
                              statusIcon = Icons.warning;
                              statusText = 'FIELD MISMATCH';
                              break;
                            case 'missing_borangb':
                              statusColor = Colors.red;
                              statusIcon = Icons.error;
                              statusText = 'NO BORANG B';
                              break;
                            case 'missing_treasurer':
                              statusColor = Colors.red;
                              statusIcon = Icons.error;
                              statusText = 'NO TREASURER';
                              break;
                            default:
                              statusColor = Colors.grey;
                              statusIcon = Icons.help;
                              statusText = 'UNKNOWN';
                          }

                          return Container(
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: statusColor.withValues(alpha: 0.3),
                              ),
                            ),
                            child: ExpansionTile(
                              leading: Icon(statusIcon, color: statusColor),
                              title: Text(
                                district.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    statusText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: statusColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    hasTreasurer
                                        ? '$churchesReported/$totalChurches churches reported'
                                        : '$totalChurches churches (no reports)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: hasMissingReports
                                          ? Colors.orange
                                          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                      fontWeight: hasMissingReports ? FontWeight.w600 : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    children: [
                                      if (hasTreasurer) ...[
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'Treasurer Report',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface,
                                              ),
                                            ),
                                            const Icon(Icons.check_circle,
                                                color: Colors.green, size: 16),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Tithe:'),
                                            Text(
                                              'RM ${NumberFormat('#,##0.00').format(item['treasurerTithe'])}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Offerings:'),
                                            Text(
                                              'RM ${NumberFormat('#,##0.00').format(item['treasurerOfferings'])}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Total:',
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold)),
                                            Text(
                                              'RM ${NumberFormat('#,##0.00').format(item['treasurerTotal'])}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                        const Divider(height: 24),
                                      ],
                                      if (hasBorangB) ...[
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'Borang B Report',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface,
                                              ),
                                            ),
                                            const Icon(Icons.check_circle,
                                                color: Colors.green, size: 16),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Tithe:'),
                                            Text(
                                              'RM ${NumberFormat('#,##0.00').format(item['borangBTithe'])}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Offerings:'),
                                            Text(
                                              'RM ${NumberFormat('#,##0.00').format(item['borangBOfferings'])}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Total:',
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold)),
                                            Text(
                                              'RM ${NumberFormat('#,##0.00').format(item['borangBTotal'])}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      ],
                                      // Show missing reports warning
                                      if (hasMissingReports && missingReports > 0) ...[
                                        const Divider(height: 24),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withValues(alpha: 0.1),
                                            border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Icon(Icons.warning_amber,
                                                      color: Colors.orange.shade700,
                                                      size: 20),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      'Missing Reports Detected',
                                                      style: TextStyle(
                                                        color: Colors.orange.shade900,
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                '$missingReports out of $totalChurches church${missingReports > 1 ? 'es' : ''} in this district did not submit treasurer reports.',
                                                style: TextStyle(
                                                  color: Colors.orange.shade800,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                'Churches that did NOT report:',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.orange.shade900,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              ...() {
                                                // Get list of churches that didn't report
                                                final missingChurches = item['churchesNotReported'] as List<Church>;

                                                return missingChurches.map((church) => Padding(
                                                  padding: const EdgeInsets.only(left: 8, top: 2),
                                                  child: Row(
                                                    children: [
                                                      Icon(Icons.church,
                                                          size: 12,
                                                          color: Colors.orange.shade700),
                                                      const SizedBox(width: 4),
                                                      Expanded(
                                                        child: Text(
                                                          church.churchName,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color: Colors.orange.shade800,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                )).toList();
                                              }(),
                                              const SizedBox(height: 4),
                                              Text(
                                                'This may explain the discrepancy between treasurer totals and Borang B.',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontStyle: FontStyle.italic,
                                                  color: Colors.orange.shade700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (!hasTreasurer) ...[
                                        const Divider(height: 24),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade50,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(Icons.warning,
                                                  color: Colors.red.shade700,
                                                  size: 20),
                                              const SizedBox(width: 8),
                                              const Expanded(
                                                child: Text(
                                                  'No treasurer reports submitted from any church in this district',
                                                  style: TextStyle(
                                                      color: Colors.red),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (!hasBorangB) ...[
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade50,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(Icons.warning,
                                                  color: Colors.red.shade700,
                                                  size: 20),
                                              const SizedBox(width: 8),
                                              const Expanded(
                                                child: Text(
                                                  'Borang B report not submitted',
                                                  style: TextStyle(
                                                      color: Colors.red),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (hasTreasurer &&
                                          hasBorangB &&
                                          difference > 0.01) ...[
                                        const Divider(height: 24),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.orange
                                                .withValues(alpha: 0.1),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text(
                                                'Difference:',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              Text(
                                                'RM ${NumberFormat('#,##0.00').format(difference)} (${discrepancyPercent.toStringAsFixed(1)}%)',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.orange,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }

  Future<void> _exportDiscrepanciesToExcel() async {
    try {
      // Create Excel workbook
      final excel = excel_pkg.Excel.createExcel();
      final sheet = excel['Financial Discrepancies'];

      // Headers
      final headers = [
        'District',
        'Church Count',
        'Status',
        'Treasurer Tithe (RM)',
        'Treasurer Offerings (RM)',
        'Treasurer Total (RM)',
        'Borang B Tithe (RM)',
        'Borang B Offerings (RM)',
        'Borang B Total (RM)',
        'Difference (RM)',
        'Discrepancy %',
      ];

      // Add headers
      for (var i = 0; i < headers.length; i++) {
        final cell = sheet.cell(
            excel_pkg.CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = excel_pkg.TextCellValue(headers[i]);
      }

      // Add data rows
      int rowIndex = 1;
      for (var item in _churchDiscrepancies) {
        final district = item['district'] as District;
        final churchCount = item['churchCount'] as int;
        final status = item['status'] as String;
        final hasTreasurer = item['hasTreasurer'] as bool;
        final hasBorangB = item['hasBorangB'] as bool;

        final row = [
          district.name,
          churchCount,
          _getStatusText(status),
          hasTreasurer ? (item['treasurerTithe'] as num).toDouble() : 0.0,
          hasTreasurer ? (item['treasurerOfferings'] as num).toDouble() : 0.0,
          hasTreasurer ? (item['treasurerTotal'] as num).toDouble() : 0.0,
          hasBorangB ? (item['borangBTithe'] as num).toDouble() : 0.0,
          hasBorangB ? (item['borangBOfferings'] as num).toDouble() : 0.0,
          hasBorangB ? (item['borangBTotal'] as num).toDouble() : 0.0,
          (item['difference'] as num?)?.toDouble() ?? 0.0,
          (item['discrepancyPercent'] as num?)?.toDouble() ?? 0.0,
        ];

        for (var i = 0; i < row.length; i++) {
          final cell = sheet.cell(excel_pkg.CellIndex.indexByColumnRow(
              columnIndex: i, rowIndex: rowIndex));
          final value = row[i];
          if (value is String) {
            cell.value = excel_pkg.TextCellValue(value);
          } else if (value is num) {
            cell.value = excel_pkg.DoubleCellValue(value.toDouble());
          }
        }
        rowIndex++;
      }

      // Generate file
      final bytes = excel.encode();
      if (bytes == null) {
        debugPrint('❌ Failed to encode Excel file');
        return;
      }

      // Save file to device
      final directory = await getApplicationDocumentsDirectory();
      final fileName =
          'Financial_Discrepancies_${DateFormat('yyyy-MM').format(_selectedMonth)}.xlsx';
      final filePath = '${directory.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      // Share the file
      await Share.shareXFiles(
        [XFile(filePath)],
        text: 'Financial Discrepancies Report',
        subject:
            'Financial Discrepancies ${DateFormat('yyyy-MM').format(_selectedMonth)}',
      );

      debugPrint('✅ Excel file exported successfully');

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Excel file downloaded successfully'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Error exporting to Excel: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error exporting: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'match':
        return 'MATCH';
      case 'discrepancy':
        return 'DISCREPANCY';
      case 'missing_borangb':
        return 'NO BORANG B';
      case 'missing_treasurer':
        return 'NO TREASURER';
      default:
        return 'UNKNOWN';
    }
  }
}
