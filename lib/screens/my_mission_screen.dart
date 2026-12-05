import 'package:pastor_report/widgets/admin_cards.dart';
import 'package:pastor_report/widgets/mission_overview_cards.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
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
  List<DistrictDiscrepancy> _churchDiscrepancies = [];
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

    setState(() {
      _isLoading = true;
      _collectionReviewCount = 0;
    });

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
            .streamDistrictCollections(
              _selectedDistrictId!,
              _allChurches
                  .where((church) => church.districtId == _selectedDistrictId)
                  .map((church) => church.id)
                  .toList(),
            )
            .listen(
              (reports) {
                _cachedFinancialReports = reports;
                _financeUnavailable = false;
                _aggregateFromCache();
              },
              onError: (e) {
                if (mounted) setState(() => _financeUnavailable = true);
                debugPrint('Financial stream error: $e');
              },
            );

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
            .listen(
              (reports) {
                _cachedFinancialReports = reports;
                _financeUnavailable = false;
                _aggregateFromCache();
              },
              onError: (e) {
                if (mounted) setState(() => _financeUnavailable = true);
                debugPrint('Financial stream error: $e');
              },
            );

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
            .listen(
              (reports) {
                _cachedFinancialReports = reports;
                _financeUnavailable = false;
                _aggregateFromCache();
              },
              onError: (e) {
                if (mounted) setState(() => _financeUnavailable = true);
                debugPrint('Financial stream error: $e');
              },
            );
        _cachedBorangBReports = [];
        break;
    }
    debugPrint('🔴 Streams subscribed — view: $_viewLevel');
  }

  List<FinancialReport> _prepareCollections(Iterable<FinancialReport> records) {
    final missionId = _overrideMissionId ?? _collectionMissionId;
    final selected = prepareCollectionReports(
      records,
      _allChurches,
      _allDistricts,
      [missionId, _getMissionNameFromId(missionId)],
    );
    if (selected.issues.length > _collectionReviewCount) {
      _collectionReviewCount = selected.issues.length;
      for (final issue in selected.issues) {
        debugPrint('⚠️ Collection report excluded — $issue');
      }
    }
    return selected.reports
        .where(
          (report) =>
              _viewLevel == ViewLevel.mission ||
              (_viewLevel == ViewLevel.district &&
                  report.districtId == _selectedDistrictId) ||
              (_viewLevel == ViewLevel.church &&
                  report.churchId == _selectedChurchId),
        )
        .toList();
  }

  /// Re-filter and re-aggregate the cached stream data for the selected month.
  /// Called on every stream event and on month change (no new Firestore query needed).
  void _aggregateFromCache() {
    if (!mounted) return;
    _collectionReviewCount = 0;
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    // Monthly filter (Comparison section + Borang B ministry stats)
    final monthlyFinancial = _prepareCollections(_cachedFinancialReports)
        .where(
          (r) =>
              r.month.year == _selectedMonth.year &&
              r.month.month == _selectedMonth.month,
        )
        .toList();

    // YTD filter Jan–selectedMonth (Financial Summary)
    final ytdFinancial = _prepareCollections(_cachedFinancialReports)
        .where(
          (r) =>
              r.month.year == _selectedMonth.year &&
              r.month.month <= _selectedMonth.month,
        )
        .toList();

    // Monthly Borang B
    final monthlyBorangB = _cachedBorangBReports
        .where(
          (r) =>
              r.month.year == _selectedMonth.year &&
              r.month.month == _selectedMonth.month,
        )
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
    final borangBTithe = monthlyBorangB.fold<double>(
      0.0,
      (s, r) => s + r.tithe,
    );
    final borangBOfferings = monthlyBorangB.fold<double>(
      0.0,
      (s, r) => s + r.offerings,
    );

    // Churches that have reported this month
    final Set<String> reportedIds = {};
    for (var r in monthlyFinancial) {
      if (r.churchId.isNotEmpty) reportedIds.add(r.churchId);
    }
    for (var r in monthlyBorangB) {
      if (r.churchId != null && r.churchId!.isNotEmpty)
        reportedIds.add(r.churchId!);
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
      _totalProfessions = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.professionOfFaith,
      );
      _totalVisitations = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.totalVisitations,
      );
      _totalLiterature = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.totalLiterature,
      );
      _totalSabbathServices = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.sabbathServices,
      );
      _totalBibleStudies = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.bibleStudies,
      );
      _totalPrayerMeetings = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.prayerMeetings,
      );
      _totalEvangelisticMeetings = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.evangelisticMeetings,
      );
      _totalWeddings = monthlyBorangB.fold<int>(0, (s, r) => s + r.weddings);
      _totalFunerals = monthlyBorangB.fold<int>(0, (s, r) => s + r.funerals);
      _totalDedications = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.dedications,
      );
      _totalMembersBeginning = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.membersBeginning,
      );
      _totalMembersEnd = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.membersEnd,
      );
      _totalHomeVisitations = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.homeVisitations,
      );
      _totalHospitalVisitations = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.hospitalVisitations,
      );
      _totalPrisonVisitations = monthlyBorangB.fold<int>(
        0,
        (s, r) => s + r.prisonVisitations,
      );
    });

    // Discrepancy analysis for mission view (computation only, no async I/O)
    if (_viewLevel == ViewLevel.mission && _allChurches.isNotEmpty) {
      _analyzeChurchDiscrepancies(monthlyFinancial, monthlyBorangB).then((_) {
        if (mounted) setState(() {});
      });
    }

    debugPrint(
      '🔄 Cache aggregated: monthly=${monthlyFinancial.length} reports, YTD=${ytdFinancial.length}, BorangB=${monthlyBorangB.length}',
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AuthProvider>(context);
    final isAuthenticated = authProvider.isAuthenticated;

    debugPrint(
      '🔄 MyMissionScreen: didChangeDependencies called - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading, authenticated: $isAuthenticated',
    );

    // Load data when dependencies are ready and either:
    // 1. Data hasn't been loaded yet, OR
    // 2. User just authenticated and data was previously skipped
    if (!_dataLoaded || (isAuthenticated && !_isLoading)) {
      debugPrint('🚀 MyMissionScreen: Starting data load');
      _loadMissionData();
    } else {
      debugPrint(
        '⚠️ MyMissionScreen: Data already loaded - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading',
      );
    }
  }

  Future<void> _loadMissionData() async {
    debugPrint('🚀🚀🚀 MyMissionScreen: _loadMissionData STARTED 🚀🚀🚀');
    debugPrint(
      '📊 MyMissionScreen: _loadMissionData called - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading',
    );

    // Prevent multiple simultaneous data loads
    if (_isLoading || _dataLoaded) {
      debugPrint('⚠️ Data loading already in progress or completed, skipping');
      return;
    }

    setState(() {
      _isLoading = true;
      _collectionReviewCount = 0;
    });
    debugPrint('🔄 MyMissionScreen: Set loading state to true');

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final isAuthenticated = authProvider.isAuthenticated;

      debugPrint(
        '👤 MyMissionScreen: Auth status - authenticated: $isAuthenticated, user: ${user?.displayName ?? 'null'}',
      );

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
        '📊 Loading data for mission: $missionName ($activeMissionId), View: $_viewLevel, User: ${user.displayName} (${user.userRole.displayName})',
      );

      // Load districts and churches based on user permissions and assignments.
      // Must match the leadership check above (line ~461) that keeps these
      // roles on the mission-level view — otherwise a role treated as
      // leadership there falls into the regular-user branch below and ends
      // up with empty _allDistricts/_allChurches.
      if (user.isSuperAdmin ||
          user.canManageMissions() ||
          user.canManageDepartments() ||
          user.isDirector ||
          user.isOfficer ||
          user.isMinisterialSecretary) {
        // Leadership sees all districts and churches in the mission
        // Load districts and churches in parallel for better performance
        final results = await Future.wait([
          _districtService.getDistrictsByMission(activeMissionId),
          _churchService.getChurchesByMission(activeMissionId),
        ]);

        _allDistricts = results[0] as List<District>;
        _allChurches = results[1] as List<Church>;

        debugPrint(
          '📍 Found ${_allDistricts.length} districts for mission $activeMissionId',
        );
        debugPrint('⛪ Found ${_allChurches.length} churches total');
      } else {
        // Regular users see data based on their assignments
        if (user.churchId != null && user.churchId!.isNotEmpty) {
          // Check if user is a pastor - pastors should see all churches in their district
          final bool isPastor =
              user.roleTitle != null &&
              (user.roleTitle!.contains('Pastor') ||
                  user.roleTitle!.contains('pastor'));

          if (isPastor) {
            // Pastors can see all churches in their district
            final userChurch = await _churchService.getChurchById(
              user.churchId!,
            );
            if (userChurch != null && userChurch.districtId != null) {
              final churchDistrict = await _districtService.getDistrictById(
                userChurch.districtId!,
              );
              if (churchDistrict != null) {
                _allDistricts = [churchDistrict];
                _allChurches = await _churchService.getChurchesByDistrict(
                  userChurch.districtId!,
                );
                debugPrint(
                  '👨‍🏫 Pastor ${user.displayName} assigned to district: ${churchDistrict.name} (${_allChurches.length} churches)',
                );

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
            final userChurch = await _churchService.getChurchById(
              user.churchId!,
            );
            if (userChurch != null && userChurch.districtId != null) {
              // Get the district for this church
              final churchDistrict = await _districtService.getDistrictById(
                userChurch.districtId!,
              );
              if (churchDistrict != null) {
                _allDistricts = [churchDistrict];
                _allChurches = [userChurch];
                debugPrint(
                  '📍 User assigned to church: ${userChurch.churchName} in district: ${churchDistrict.name}',
                );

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
          final userDistrict = await _districtService.getDistrictById(
            user.district!,
          );
          if (userDistrict != null) {
            _allDistricts = [userDistrict];
            _allChurches = await _churchService.getChurchesByDistrict(
              user.district!,
            );
            debugPrint(
              '📍 User assigned to district: ${userDistrict.name} (${userDistrict.id})',
            );
            debugPrint(
              '⛪ Found ${_allChurches.length} churches in user\'s district',
            );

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
          '✅✅✅ MyMissionScreen: Data loading COMPLETED - _dataLoaded: $_dataLoaded, _isLoading: $_isLoading ✅✅✅',
        );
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
    _totalMembers = _allChurches.fold<int>(
      0,
      (sum, c) => sum + (c.memberCount ?? 0),
    );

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
      debugPrint(
        '📊 Churches with Treasurer reports: ${treasurerReports.where((r) => r.churchId.isNotEmpty).length}',
      );
      debugPrint(
        '📊 Churches with Borang B reports: ${borangBReports.where((r) => r.churchId != null && r.churchId!.isNotEmpty).length}',
      );
      debugPrint('📊 Total unique churches with reports: $reportedChurches');
    } catch (e) {
      debugPrint('⚠️ Could not count reports: $e');
    }
    _churchesWithReports = reportedChurches;

    // Load financial data from TREASURER reports and BORANG B reports in parallel
    try {
      debugPrint(
        '🔍 Querying financial data for missionId: $missionId, month: $_selectedMonth',
      );
      debugPrint(
        '🔍 Month for query: year=${_selectedMonth.year}, month=${_selectedMonth.month}',
      );

      final results = await Future.wait([
        _financialService.getMissionAggregateByMonth(missionId, _selectedMonth),
        _borangBService.getMissionFinancialByMonth(
          missionId,
          _selectedMonth.year,
          _selectedMonth.month,
        ),
        _financialService.getReportsByMonth(
          _selectedMonth,
          missionId: missionId,
        ),
        _borangBService.getReportsByMissionAndMonth(
          missionId,
          _selectedMonth.year,
          _selectedMonth.month,
        ),
      ]);

      _financialData = results[0] as Map<String, double>;
      _borangBFinancialData = results[1] as Map<String, double>;
      final treasurerReports = results[2] as List<FinancialReport>;
      _financialData = collectionTotals(_prepareCollections(treasurerReports));
      final borangBReports = results[3] as List<BorangBData>;

      // YTD Treasurer aggregate for Financial Summary (Jan–selected month)
      final ytdStart = DateTime(_selectedMonth.year, 1, 1);
      final ytdEnd = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
        0,
        23,
        59,
        59,
      );
      final ytdReports = await _financialService.getReportsByDateRange(
        ytdStart,
        ytdEnd,
        missionId: missionId,
      );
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
      debugPrint(
        '✅ MISSION YTD Treasurer (summary, Jan–${_selectedMonth.month}/${_selectedMonth.year}): Total=${(ytdTithe + ytdOfferings + ytdSpecial).toStringAsFixed(2)}',
      );

      debugPrint('✅ MISSION Level - Treasurer Financial data loaded:');
      debugPrint(
        '   Tithe: RM ${(_financialData['tithe'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint(
        '   Offerings: RM ${(_financialData['offerings'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint(
        '   Special Offerings: RM ${(_financialData['specialOfferings'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint(
        '   Total: RM ${(_financialData['total'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint('✅ MISSION Level - Borang B Financial data loaded:');
      debugPrint(
        '   Tithe: RM ${(_borangBFinancialData['tithe'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint(
        '   Offerings: RM ${(_borangBFinancialData['offerings'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint(
        '   Total: RM ${(_borangBFinancialData['total'] ?? 0.0).toStringAsFixed(2)}',
      );
      debugPrint('📊 Treasurer reports count: ${treasurerReports.length}');
      debugPrint('📊 Borang B reports raw count: ${borangBReports.length}');

      // Show sample treasurer reports to check missionId
      if (treasurerReports.isNotEmpty) {
        debugPrint('📋 Sample Treasurer Reports (first 3):');
        for (var report in treasurerReports.take(3)) {
          debugPrint(
            '   - Church: ${report.churchId}, MissionID: ${report.missionId}, '
            'Tithe: ${report.tithe}, Offerings: ${report.offerings}',
          );
        }
      } else {
        debugPrint('⚠️ No treasurer reports found for this mission!');
      }

      _totalBorangBReports = borangBReports.length;
      debugPrint('📋 Total Borang B reports set to: $_totalBorangBReports');

      // Aggregate Borang B ministry statistics
      _totalBaptisms = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.baptisms,
      );
      _totalProfessions = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.professionOfFaith,
      );
      _totalVisitations = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.totalVisitations,
      );
      _totalLiterature = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.totalLiterature,
      );
      _totalSabbathServices = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.sabbathServices,
      );
      _totalBibleStudies = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.bibleStudies,
      );
      _totalPrayerMeetings = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.prayerMeetings,
      );
      _totalEvangelisticMeetings = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.evangelisticMeetings,
      );
      _totalWeddings = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.weddings,
      );
      _totalFunerals = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.funerals,
      );
      _totalDedications = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.dedications,
      );
      _totalMembersBeginning = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.membersBeginning,
      );
      _totalMembersEnd = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.membersEnd,
      );
      _totalHomeVisitations = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.homeVisitations,
      );
      _totalHospitalVisitations = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.hospitalVisitations,
      );
      _totalPrisonVisitations = borangBReports.fold<int>(
        0,
        (sum, r) => sum + r.prisonVisitations,
      );

      debugPrint(
        '📊 Borang B Stats - Baptisms: $_totalBaptisms, Professions: $_totalProfessions, Visitations: $_totalVisitations',
      );

      // Analyze church-by-church discrepancies
      await _analyzeChurchDiscrepancies(
        _prepareCollections(treasurerReports),
        borangBReports,
      );
    } catch (e) {
      debugPrint('⚠️ Could not load financial data: $e');
      _financialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0,
      };
      _ytdFinancialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0,
      };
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

  /// Reconciles church Treasurer reports against district Borang B reports.
  /// Delegates to [districtDiscrepancies], which mirrors the web app's
  /// `districtDiscrepancies` (src/lib/missionReporting.ts) so both apps
  /// agree on what counts as a match or a discrepancy.
  Future<void> _analyzeChurchDiscrepancies(
    List<FinancialReport> treasurerReports,
    List<BorangBData> borangBReports,
  ) async {
    _churchDiscrepancies = districtDiscrepancies(
      _allDistricts,
      _allChurches,
      treasurerReports,
      borangBReports,
    );

    _churchesWithBothReports = _churchDiscrepancies
        .where((d) => d.hasTreasurer && d.hasBorangB)
        .fold<int>(0, (sum, d) => sum + d.churchesWithTreasurerReports);
    _churchesWithOnlyTreasurer = _churchDiscrepancies
        .where((d) => d.status == 'missing_borangb')
        .fold<int>(0, (sum, d) => sum + d.churchesWithTreasurerReports);
    _churchesWithOnlyBorangB = _churchDiscrepancies
        .where((d) => d.status == 'missing_treasurer')
        .length;
    _churchesWithDiscrepancies = _churchDiscrepancies
        .where((d) => d.status == 'discrepancy' || d.status == 'field_mismatch')
        .length;

    debugPrint('📊 Discrepancy Analysis Complete:');
    debugPrint(
      '   - Districts with both reports: ${_churchDiscrepancies.where((d) => d.hasTreasurer && d.hasBorangB).length}',
    );
    debugPrint(
      '   - Districts with only treasurer: $_churchesWithOnlyTreasurer',
    );
    debugPrint('   - Districts with only Borang B: $_churchesWithOnlyBorangB');
    debugPrint(
      '   - Districts with discrepancies: $_churchesWithDiscrepancies',
    );
    debugPrint(
      '   - Total entries in discrepancy list: ${_churchDiscrepancies.length}',
    );
  }

  /// Fetch financial reports for the selected district for the selected month.
  Future<List<FinancialReport>> _getDistrictFinancialReports() async {
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    final raw = await Future.wait([
      _financialService.getReportsByMonth(
        _selectedMonth,
        districtId: _selectedDistrictId!,
      ),
      ..._allChurches
          .where((church) => church.districtId == _selectedDistrictId)
          .map((church) => _financialService.getReportsByChurch(church.id)),
    ]);
    final reports = _prepareCollections(raw.expand((items) => items))
        .where(
          (report) =>
              report.month.year == _selectedMonth.year &&
              report.month.month == _selectedMonth.month,
        )
        .toList();

    if (reports.isNotEmpty) return reports;

    if (user?.userRole == UserRole.districtPastor && user?.uid != null) {
      debugPrint(
        '📋 Financial: districtId query returned 0, trying submittedBy fallback',
      );
      final fallback = await _financialService.getReportsBySubmitterAndMonth(
        user!.uid,
        _selectedMonth,
      );
      if (fallback.isNotEmpty) {
        debugPrint(
          '📋 Financial fallback: found ${fallback.length} reports by submittedBy',
        );
        return fallback;
      }
    }
    return reports;
  }

  /// Fetch Borang B reports for the selected district for the selected month.
  Future<List<BorangBData>> _getDistrictBorangBReports() async {
    final user = Provider.of<AuthProvider>(context, listen: false).user;

    final reports = await _borangBService.getReportsByDistrictAndMonth(
      _selectedDistrictId!,
      _selectedMonth.year,
      _selectedMonth.month,
    );

    if (reports.isNotEmpty) return reports;

    if (user?.userRole == UserRole.districtPastor) {
      final fallback = await _borangBService
          .getReportByUserAndMonth(
            user!.uid,
            _selectedMonth.year,
            _selectedMonth.month,
          )
          .then((r) => r != null ? [r] : <BorangBData>[]);
      if (fallback.isNotEmpty) {
        debugPrint(
          '📋 Borang B: districtId query returned 0, fell back to userId — found ${fallback.length} reports',
        );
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

    final churches = _allChurches
        .where((c) => c.districtId == _selectedDistrictId)
        .toList();

    _totalDistricts = 1;
    _totalChurches = churches.length;
    _totalMembers = churches.fold<int>(
      0,
      (sum, c) => sum + (c.memberCount ?? 0),
    );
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
    debugPrint(
      '📊 District monthly: Treasurer=${treasurerReports.length}, Borang B=${borangBReports.length}, Unique churches=$_churchesWithReports',
    );

    try {
      // Monthly Borang B aggregates (for Financial Comparison + Ministry Stats)
      final borangBTithe = borangBReports.fold<double>(
        0.0,
        (s, r) => s + r.tithe,
      );
      final borangBOfferings = borangBReports.fold<double>(
        0.0,
        (s, r) => s + r.offerings,
      );
      _borangBFinancialData = {
        'tithe': borangBTithe,
        'offerings': borangBOfferings,
        'total': borangBTithe + borangBOfferings,
      };
      _totalBorangBReports = borangBReports.length;

      // Borang B ministry statistics (monthly)
      _totalBaptisms = borangBReports.fold<int>(0, (s, r) => s + r.baptisms);
      _totalProfessions = borangBReports.fold<int>(
        0,
        (s, r) => s + r.professionOfFaith,
      );
      _totalVisitations = borangBReports.fold<int>(
        0,
        (s, r) => s + r.totalVisitations,
      );
      _totalLiterature = borangBReports.fold<int>(
        0,
        (s, r) => s + r.totalLiterature,
      );
      _totalSabbathServices = borangBReports.fold<int>(
        0,
        (s, r) => s + r.sabbathServices,
      );
      _totalBibleStudies = borangBReports.fold<int>(
        0,
        (s, r) => s + r.bibleStudies,
      );
      _totalPrayerMeetings = borangBReports.fold<int>(
        0,
        (s, r) => s + r.prayerMeetings,
      );
      _totalEvangelisticMeetings = borangBReports.fold<int>(
        0,
        (s, r) => s + r.evangelisticMeetings,
      );
      _totalWeddings = borangBReports.fold<int>(0, (s, r) => s + r.weddings);
      _totalFunerals = borangBReports.fold<int>(0, (s, r) => s + r.funerals);
      _totalDedications = borangBReports.fold<int>(
        0,
        (s, r) => s + r.dedications,
      );
      _totalMembersBeginning = borangBReports.fold<int>(
        0,
        (s, r) => s + r.membersBeginning,
      );
      _totalMembersEnd = borangBReports.fold<int>(
        0,
        (s, r) => s + r.membersEnd,
      );
      _totalHomeVisitations = borangBReports.fold<int>(
        0,
        (s, r) => s + r.homeVisitations,
      );
      _totalHospitalVisitations = borangBReports.fold<int>(
        0,
        (s, r) => s + r.hospitalVisitations,
      );
      _totalPrisonVisitations = borangBReports.fold<int>(
        0,
        (s, r) => s + r.prisonVisitations,
      );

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
        'custom': collectionTotals(
          _prepareCollections(treasurerReports),
        )['custom']!,
        'total': collectionTotals(
          _prepareCollections(treasurerReports),
        )['total']!,
      };
      debugPrint(
        '✅ DISTRICT Monthly Treasurer (comparison): Tithe=${trTithe.toStringAsFixed(2)}, Total=${(trTithe + trOfferings + trSpecial).toStringAsFixed(2)}',
      );
      debugPrint(
        '✅ DISTRICT Monthly Borang B (comparison): Tithe=${borangBTithe.toStringAsFixed(2)}, Total=${(borangBTithe + borangBOfferings).toStringAsFixed(2)}',
      );
    } catch (e) {
      debugPrint('⚠️ Error aggregating district monthly data: $e');
      _financialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0,
      };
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
    }

    // --- YTD Treasurer data (Jan–selected month) for Financial Summary ---
    try {
      final ytdStart = DateTime(_selectedMonth.year, 1, 1);
      final ytdEnd = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
        0,
        23,
        59,
        59,
      );
      List<FinancialReport> ytdReports = await _financialService
          .getReportsByDateRange(
            ytdStart,
            ytdEnd,
            districtId: _selectedDistrictId!,
          );
      final churchCopies = await Future.wait(
        _allChurches
            .where((church) => church.districtId == _selectedDistrictId)
            .map((church) => _financialService.getReportsByChurch(church.id)),
      );
      ytdReports =
          _prepareCollections([
                ...ytdReports,
                ...churchCopies.expand((items) => items),
              ])
              .where(
                (report) =>
                    report.month.year == _selectedMonth.year &&
                    report.month.month <= _selectedMonth.month,
              )
              .toList();

      if (ytdReports.isEmpty &&
          user?.userRole == UserRole.districtPastor &&
          user?.uid != null) {
        ytdReports = await _financialService.getReportsBySubmitterAndDateRange(
          user!.uid,
          ytdStart,
          ytdEnd,
        );
        if (ytdReports.isNotEmpty) {
          debugPrint(
            '📋 YTD Financial fallback: found ${ytdReports.length} reports by submittedBy',
          );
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
      debugPrint(
        '✅ DISTRICT YTD Treasurer (summary, Jan–${_selectedMonth.month}/${_selectedMonth.year}): Total=${(ytdTithe + ytdOfferings + ytdSpecial).toStringAsFixed(2)}',
      );
    } catch (e) {
      debugPrint('⚠️ Could not load YTD financial data: $e');
      _ytdFinancialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0,
      };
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
    final churchReports =
        _prepareCollections(
              await _financialService.getReportsByChurch(_selectedChurchId!),
            )
            .where(
              (report) =>
                  report.month.year == _selectedMonth.year &&
                  report.month.month == _selectedMonth.month,
            )
            .toList();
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
      debugPrint(
        '✅ CHURCH Level - Monthly data: Total=${report.totalFinancial.toStringAsFixed(2)}',
      );
    } else {
      _financialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0,
      };
      debugPrint('⚠️ CHURCH Level - No monthly report found for this church');
    }

    // YTD data (Jan–selected month) → Financial Summary
    try {
      final allReports = await _financialService.getReportsByChurch(
        _selectedChurchId!,
      );
      final ytdReports = allReports
          .where(
            (r) =>
                r.month.year == _selectedMonth.year &&
                r.month.month <= _selectedMonth.month,
          )
          .toList();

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
      debugPrint(
        '✅ CHURCH YTD (Jan–${_selectedMonth.month}/${_selectedMonth.year}): Total=${(ytdTithe + ytdOfferings + ytdSpecial).toStringAsFixed(2)}',
      );
    } catch (e) {
      debugPrint('⚠️ Could not load church YTD data: $e');
      _ytdFinancialData = {
        'tithe': 0.0,
        'offerings': 0.0,
        'specialOfferings': 0.0,
        'total': 0.0,
      };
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
        '🧹 Removed ${originalDistrictCount - _allDistricts.length} duplicate districts',
      );
    }

    final originalChurchCount = _allChurches.length;
    _allChurches = _dedupeChurches(_allChurches);
    if (_allChurches.length != originalChurchCount) {
      debugPrint(
        '🧹 Removed ${originalChurchCount - _allChurches.length} duplicate churches',
      );
    }

    if (_selectedDistrictId != null &&
        !_allDistricts.any((district) => district.id == _selectedDistrictId)) {
      debugPrint(
        'ℹ️ Resetting selected district (prev: $_selectedDistrictId) because it is no longer available',
      );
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
        'ℹ️ Resetting selected church (prev: $_selectedChurchId) because it is no longer available',
      );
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
      return const NavigationPageSurface(
        pattern: LineBackgroundPattern.admin,
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    if (!authProvider.isAuthenticated) {
      return NavigationPageSurface(
        pattern: LineBackgroundPattern.admin,
        child: Scaffold(body: _buildLoginPrompt()),
      );
    }

    if (user?.mission == null) {
      return NavigationPageSurface(
        pattern: LineBackgroundPattern.admin,
        child: Scaffold(body: _buildNoMissionAssigned()),
      );
    }

    return NavigationPageSurface(
      pattern: LineBackgroundPattern.admin,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          maxWidth: 1100,
          child: RefreshIndicator(
            onRefresh: _loadMissionData,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                _buildModernAppBar(user!),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(
                    child: MissionOverviewScopePanel(
                      scopeSelector: _buildViewSelector(user),
                      periodSelector: _buildMonthSelector(),
                      missionSelector: user.isSuperAdmin
                          ? _buildMissionSelector()
                          : null,
                      locationSelector:
                          _viewLevel == ViewLevel.district ||
                              _viewLevel == ViewLevel.church
                          ? _buildFilterSelector()
                          : null,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      _buildOrganizationalStats(),
                      _buildReportingStatus(),
                      if (user.userRole == UserRole.districtPastor &&
                          _viewLevel == ViewLevel.district)
                        _buildBorangBStatusCard(),
                      if (user.userRole == UserRole.districtPastor &&
                          _viewLevel == ViewLevel.district)
                        _buildChurchLedgerDistrictSummaryCard(),
                      if (_collectionReviewCount > 0 || _financeUnavailable)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _financeUnavailable
                                ? 'Finance data unavailable or incomplete. Refresh before relying on totals.'
                                : 'Assignment review required: $_collectionReviewCount collection report(s) excluded.',
                          ),
                        ),
                      _buildFinancialSummary(),
                      if (_canViewBorangBComparison(user)) ...[
                        _buildFinancialComparison(),
                        _buildBorangBStats(),
                      ],
                      const SizedBox(height: 112),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: navigationActionInset(
          context,
          _buildFloatingActionMenu(user),
        ),
      ),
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
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              'Please login to view your mission data',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Colors.grey),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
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
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              'You are not currently assigned to a mission.\nPlease contact your administrator.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernAppBar(UserModel user) {
    final district = user.userRole == UserRole.districtPastor;
    return NavigationPageHeader(
      title: district ? 'My District' : 'My Mission',
      subtitle: district
          ? (_allDistricts.isNotEmpty
                ? _allDistricts.first.name
                : (user.district ?? 'District overview'))
          : _getMissionNameFromId(_overrideMissionId ?? user.mission),
      icon: district ? Icons.location_city_outlined : Icons.business_outlined,
      details: Text(
        DateFormat('MMMM yyyy').format(_selectedMonth),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _loadMissionData,
        ),
      ],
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
    final bool isPastor =
        user.roleTitle != null &&
        (user.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'));

    // Regular users (not super admin or mission admin) can only see district and church views
    final bool canViewMission = isSuperAdmin || isMissionAdmin;
    // District view is available for all users who have district access or higher
    bool canViewDistrict =
        canViewMission ||
        hasDistrict ||
        hasSpecificChurch ||
        (!isSuperAdmin && !isMissionAdmin);
    // Church view is available for all users who have district or church access
    bool canViewChurch =
        canViewMission ||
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

    return MissionScopeSelector<ViewLevel>(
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
            label: const Text('District'),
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
              final bool isPastor =
                  user.roleTitle != null &&
                  (user.roleTitle!.contains('Pastor') ||
                      user.roleTitle!.contains('pastor'));
              if (isPastor && _allDistricts.isNotEmpty) {
                _selectedDistrictId = _allDistricts.first.id;
                debugPrint(
                  '👨‍🏫 Auto-selected pastor district: ${_allDistricts.first.name} (${_allDistricts.first.id})',
                );
              }
            }
          } else if (_viewLevel == ViewLevel.church) {
            // For users with specific church, auto-select their church
            if (hasSpecificChurch) {
              _selectedChurchId = user.churchId;
              debugPrint('📍 Auto-selected specific church: ${user.churchId}');
            } else if (hasDistrict && _allChurches.isNotEmpty) {
              // For users with district access, auto-select the first church
              _selectedChurchId = _allChurches.first.id;
              debugPrint(
                '📍 Auto-selected first church in district: ${_allChurches.first.id} (${_allChurches.first.churchName})',
              );
            } else {
              _selectedChurchId = null;
              debugPrint('⚠️ No church auto-selected for church view');
            }
          }
        });
        _refreshViewData();
      },
    );
  }

  Widget _buildFilterSelector() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    final bool isSuperAdmin = user?.isSuperAdmin ?? false;
    final bool isMissionAdmin =
        (user?.canManageMissions() ?? false) ||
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
    final bool isPastor =
        user?.roleTitle != null &&
        (user!.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'));
    final bool canSelectChurch =
        isSuperAdmin ||
        isMissionAdmin ||
        (hasDistrict && !hasSpecificChurch) ||
        (hasSpecificChurch && isPastor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_viewLevel == ViewLevel.district) ...[
          // District pastors have a fixed district — show a label chip instead
          // of a disabled dropdown that clutters the UI.
          if (user?.userRole == UserRole.districtPastor) ...[
            Row(
              children: [
                Icon(
                  Icons.location_city,
                  size: 18,
                  color: AppColors.primaryLight,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Chip(
                    label: Text(
                      _allDistricts.isNotEmpty
                          ? '${_allDistricts.first.name} (${_allDistricts.first.code})'
                          : (user?.district ?? 'My District'),
                      style: TextStyle(
                        color: AppColors.primaryLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: AppColors.primaryLight.withValues(
                      alpha: 0.1,
                    ),
                    side: BorderSide(
                      color: AppColors.primaryLight.withValues(alpha: 0.3),
                    ),
                  ),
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
                        final fallbackId = districts.isNotEmpty
                            ? districts.first.id
                            : null;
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
                      fillColor: Theme.of(
                        context,
                      ).colorScheme.surface.withAlpha(190),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      prefixIcon: Icon(
                        Icons.location_city,
                        color: AppColors.primaryLight,
                      ),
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
                  initialValue:
                      _selectedChurchId != null &&
                          _allChurches.any((c) => c.id == _selectedChurchId)
                      ? _selectedChurchId
                      : (_allChurches.isNotEmpty
                            ? _allChurches.first.id
                            : null),
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Theme.of(
                      context,
                    ).colorScheme.surface.withAlpha(190),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    prefixIcon: Icon(
                      Icons.church,
                      color: AppColors.primaryLight,
                    ),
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
                  disabledHint:
                      (hasSpecificChurch && !isPastor) &&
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
    );
  }

  Widget _buildMonthSelector() => MissionPeriodSelector(
    month: _selectedMonth,
    onPrevious: () => _changeMonth(-1),
    onNext: () => _changeMonth(1),
  );

  Widget _buildFinancialSummary() {
    final totalTithe = _ytdFinancialData['tithe'] ?? 0.0;
    final totalOfferings = _ytdFinancialData['offerings'] ?? 0.0;
    final totalSpecial =
        (_ytdFinancialData['specialOfferings'] ?? 0.0) +
        (_ytdFinancialData['custom'] ?? 0.0);
    final grandTotal = _ytdFinancialData['total'] ?? 0.0;
    final period = 'Jan – ${DateFormat('MMM yyyy').format(_selectedMonth)}';
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Collections',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          ResponsiveCardGrid(
            minCardWidth: 210,
            maxColumns: 4,
            children: [
              MissionCollectionSummary(amount: grandTotal, period: period),
              _buildModernFinancialCard(
                'Tithe',
                totalTithe,
                Icons.volunteer_activism_outlined,
                const Color(0xFF428F82),
                grandTotal > 0 ? totalTithe / grandTotal * 100 : 0,
              ),
              _buildModernFinancialCard(
                'Offerings',
                totalOfferings,
                Icons.card_giftcard_outlined,
                const Color(0xFF5884B8),
                grandTotal > 0 ? totalOfferings / grandTotal * 100 : 0,
              ),
              _buildModernFinancialCard(
                'Special & custom',
                totalSpecial,
                Icons.stars_outlined,
                const Color(0xFFBA8A45),
                grandTotal > 0 ? totalSpecial / grandTotal * 100 : 0,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'One report per church/month: approved, submitted, then draft. Draft-only amounts are provisional.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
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
  ) => StatisticCard(
    label: label,
    value: 'RM ${NumberFormat('#,##0.00').format(amount)}',
    icon: icon,
    accent: color,
    valueFontSize: 22,
    cornerIconPattern: true,
    supportingText: '${percentage.toStringAsFixed(1)}% of collection',
  );

  Widget _buildOrganizationalStats() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'At a glance',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          ResponsiveCardGrid(
            minCardWidth: 130,
            children: [
              _buildStatCard(
                'Districts',
                _totalDistricts.toString(),
                Icons.location_city,
                const Color(0xFF5884B8),
              ),
              _buildStatCard(
                'Churches',
                _totalChurches.toString(),
                Icons.church,
                const Color(0xFF428F82),
              ),
              _buildStatCard(
                'Staff',
                _totalStaff.toString(),
                Icons.people,
                const Color(0xFF8B78AA),
              ),
              _buildStatCard(
                'Members',
                NumberFormat('#,###').format(_totalMembers),
                Icons.groups,
                const Color(0xFFB67588),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
  ) => StatisticCard(label: label, value: value, icon: icon, accent: color);

  Widget _buildReportingStatus() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: MissionReportingCoverage(
      reported: _churchesWithReports,
      total: _totalChurches,
    ),
  );

  Widget _buildFinancialComparison() {
    final treasurerTithe = _financialData['tithe'] ?? 0.0;
    final treasurerOfferings = _financialData['offerings'] ?? 0.0;
    final treasurerTotal = treasurerTithe + treasurerOfferings;

    final borangBTithe = _borangBFinancialData['tithe'] ?? 0.0;
    final borangBOfferings = _borangBFinancialData['offerings'] ?? 0.0;
    final borangBTotal = _borangBFinancialData['total'] ?? 0.0;

    // Use like-for-like amounts, one denominator and the reconciliation tolerance.
    final titheDiscrepancy = collectionDifferencePercent(
      treasurerTithe,
      borangBTithe,
    );
    final offeringsDiscrepancy = collectionDifferencePercent(
      treasurerOfferings,
      borangBOfferings,
    );
    final totalDiscrepancy = collectionDifferencePercent(
      treasurerTotal,
      borangBTotal,
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Financial Comparison',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              OutlinedButton.icon(
                onPressed: _showDetailedDiscrepancyReport,
                icon: const Icon(Icons.assignment_outlined, size: 18),
                label: const Text('Details'),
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
          ResponsiveCardGrid(
            minCardWidth: 145,
            maxColumns: 4,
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
          const SizedBox(height: 16),
          _buildComparisonCard(
            'Tithe',
            treasurerTithe,
            borangBTithe,
            titheDiscrepancy,
          ),
          const SizedBox(height: 12),
          _buildComparisonCard(
            'Offerings',
            treasurerOfferings,
            borangBOfferings,
            offeringsDiscrepancy,
          ),
          const SizedBox(height: 12),
          _buildComparisonCard(
            'Total',
            treasurerTotal,
            borangBTotal,
            totalDiscrepancy,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryStat(
    String label,
    String value,
    IconData icon,
    Color color,
  ) => StatisticCard(
    label: label,
    value: value,
    icon: icon,
    accent: color,
    valueFontSize: 26,
  );

  Widget _buildComparisonCard(
    String label,
    double treasurerAmount,
    double borangBAmount,
    double discrepancyPercent,
  ) {
    final difference = treasurerAmount - borangBAmount;
    final isMatch = collectionAmountsMatch(treasurerAmount, borangBAmount);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: navigationCardDecoration(
        context,
        accent: isMatch ? const Color(0xFF428F82) : const Color(0xFFBA8A45),
      ).copyWith(boxShadow: const []),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 8,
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
          ResponsiveCardGrid(
            minCardWidth: 200,
            maxColumns: 2,
            children: [
              Column(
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
              Column(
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
            ],
          ),
          if (!isMatch) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: navigationCardDecoration(context),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 4,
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
    if (districtId == null || districtId.isEmpty)
      return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: FutureBuilder<Map<String, double>>(
        future: ChurchLedgerService.instance.getLedgerAggregateByDistrict(
          districtId,
          _selectedMonth,
        ),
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
            decoration: navigationCardDecoration(
              context,
            ).copyWith(boxShadow: const []),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.menu_book,
                      color: AppColorUtils.AppColors.primaryLight,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Church Ledgers — $monthLabel',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColorUtils.AppColors.primaryLight,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ResponsiveCardGrid(
                  minCardWidth: 155,
                  maxColumns: 3,
                  children: [
                    _ledgerMiniStat('Income', income, Colors.green),
                    _ledgerMiniStat('Expense', expense, Colors.red),
                    _ledgerMiniStat(
                      'Net',
                      net,
                      AppColorUtils.AppColors.primaryLight,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _ledgerMiniStat(String label, double value, Color color) =>
      StatisticCard(
        label: label,
        value: 'RM ${NumberFormat('#,##0.00').format(value)}',
        icon: label == 'Expense'
            ? Icons.north_east_rounded
            : Icons.account_balance_wallet_outlined,
        accent: color,
        valueFontSize: 22,
      );

  Widget _buildBorangBStatusCard() {
    final submitted = _districtPastorBorangB != null;
    final month = DateFormat('MMMM yyyy').format(_selectedMonth);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: AdminToolTile(
        title: submitted ? 'Borang B submitted' : 'Borang B not submitted',
        subtitle: submitted
            ? '$month · View your report'
            : '$month · Submit your monthly report',
        icon: submitted ? Icons.task_alt_rounded : Icons.assignment_outlined,
        accent: submitted ? const Color(0xFF428F82) : const Color(0xFFBA8A45),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const BorangBScreen()),
          );
          if (mounted) {
            setState(() => _dataLoaded = false);
            _loadMissionData();
          }
        },
      ),
    );
  }

  Widget _buildBorangBStats() {
    final groups = <String, List<Widget>>{
      'Membership & soul winning': [
        _buildMiniStatCard(
          'Baptisms',
          _totalBaptisms,
          Icons.water_drop_outlined,
          const Color(0xFF428F82),
        ),
        _buildMiniStatCard(
          'Professions',
          _totalProfessions,
          Icons.favorite_outline,
          const Color(0xFF428F82),
        ),
        _buildMiniStatCard(
          'Beginning',
          _totalMembersBeginning,
          Icons.person_outline,
          const Color(0xFF5884B8),
        ),
        _buildMiniStatCard(
          'End of month',
          _totalMembersEnd,
          Icons.people_outline,
          const Color(0xFF5884B8),
        ),
        _buildMiniStatCard(
          'Net change',
          _totalMembersEnd - _totalMembersBeginning,
          _totalMembersEnd >= _totalMembersBeginning
              ? Icons.trending_up
              : Icons.trending_down,
          _totalMembersEnd >= _totalMembersBeginning
              ? const Color(0xFF428F82)
              : const Color(0xFFB67588),
        ),
      ],
      'Ministry & outreach': [
        _buildMiniStatCard(
          'Sabbath services',
          _totalSabbathServices,
          Icons.church_outlined,
          const Color(0xFF5884B8),
        ),
        _buildMiniStatCard(
          'Bible studies',
          _totalBibleStudies,
          Icons.menu_book_outlined,
          const Color(0xFFBA8A45),
        ),
        _buildMiniStatCard(
          'Prayer meetings',
          _totalPrayerMeetings,
          Icons.volunteer_activism_outlined,
          const Color(0xFFB67588),
        ),
        _buildMiniStatCard(
          'Evangelistic meetings',
          _totalEvangelisticMeetings,
          Icons.record_voice_over_outlined,
          const Color(0xFFBA8A45),
        ),
        _buildMiniStatCard(
          'Home visits',
          _totalHomeVisitations,
          Icons.home_outlined,
          const Color(0xFF8B78AA),
        ),
        _buildMiniStatCard(
          'Hospital visits',
          _totalHospitalVisitations,
          Icons.local_hospital_outlined,
          const Color(0xFF8B78AA),
        ),
        _buildMiniStatCard(
          'Prison visits',
          _totalPrisonVisitations,
          Icons.gavel_outlined,
          const Color(0xFF8B78AA),
        ),
        _buildMiniStatCard(
          'Literature',
          _totalLiterature,
          Icons.library_books_outlined,
          const Color(0xFF428F82),
        ),
      ],
      'Special events': [
        _buildMiniStatCard(
          'Weddings',
          _totalWeddings,
          Icons.favorite_outline,
          const Color(0xFFB67588),
        ),
        _buildMiniStatCard(
          'Funerals',
          _totalFunerals,
          Icons.local_florist_outlined,
          const Color(0xFF8B78AA),
        ),
        _buildMiniStatCard(
          'Dedications',
          _totalDedications,
          Icons.child_care_outlined,
          const Color(0xFFBA8A45),
        ),
      ],
    };
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ministry activity',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Based on $_totalBorangBReports Borang B reports submitted',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          for (final group in groups.entries) ...[
            const SizedBox(height: 20),
            Text(
              group.key,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ResponsiveCardGrid(
              minCardWidth: 130,
              maxColumns: group.value.length == 5
                  ? 5
                  : group.value.length == 3
                  ? 3
                  : 4,
              children: group.value,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniStatCard(
    String label,
    int value,
    IconData icon,
    Color color,
  ) => StatisticCard(
    label: label,
    value: '$value',
    icon: icon,
    accent: color,
    valueFontSize: 26,
  );

  Widget _buildMissionSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.admin_panel_settings,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'Mission',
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
              '🔍 Mission Selector - ConnectionState: ${snapshot.connectionState}',
            );
            debugPrint('🔍 Mission Selector - hasData: ${snapshot.hasData}');
            debugPrint('🔍 Mission Selector - hasError: ${snapshot.hasError}');
            if (snapshot.hasError) {
              debugPrint('❌ Mission Selector Error: ${snapshot.error}');
            }
            if (snapshot.hasData) {
              debugPrint(
                '📋 Mission Selector - Found ${snapshot.data!.length} missions',
              );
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
            final authProvider = Provider.of<AuthProvider>(
              context,
              listen: false,
            );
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
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                prefixIcon: Icon(Icons.business, color: AppColors.primaryLight),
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
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ],
      ],
    );
  }

  // Helper method to check if user can manage financial reports
  bool _canManageFinancialReports(UserModel user) {
    // Super admins and mission admins can always manage reports
    if (user.isSuperAdmin ||
        user.canManageMissions() ||
        user.canManageDepartments()) {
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
    if (user.canManageMissions() || user.canManageDepartments()) return true;
    if (user.isDirector || user.isOfficer || user.isMinisterialSecretary)
      return true;
    // District pastors can see the Borang B comparison for their district
    if (user.userRole == UserRole.districtPastor) return true;
    return false;
  }

  // Helper method to get churches user can manage
  List<Church> _getManageableChurches(UserModel user) {
    if (user.isSuperAdmin ||
        user.canManageMissions() ||
        user.canManageDepartments()) {
      // Admins can manage all churches in the mission
      return _allChurches;
    }

    if (user.roleTitle != null &&
        (user.roleTitle!.contains('Pastor') ||
            user.roleTitle!.contains('pastor'))) {
      // Pastors can manage churches in their district
      if (user.churchId != null && user.churchId!.isNotEmpty) {
        final userChurch = _allChurches
            .where((c) => c.id == user.churchId)
            .firstOrNull;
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
      tooltip: 'Financial report actions',
      onPressed: () => _showFinancialReportActions(user),
      backgroundColor: AppColors.primaryLight,
      child: const Icon(Icons.account_balance_wallet, color: Colors.white),
    );
  }

  void _showFinancialReportActions(UserModel user) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: navigationCardDecoration(context).copyWith(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(20),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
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
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) => AdminToolTile(
    title: title,
    subtitle: subtitle,
    icon: icon,
    accent: const Color(0xFF5884B8),
    onTap: onTap,
  );

  void _addNewFinancialReport(UserModel user) {
    final manageableChurches = _getManageableChurches(user);

    if (manageableChurches.isEmpty) {
      _showSnackBar(
        'No churches available for creating reports',
        isError: true,
      );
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
      MaterialPageRoute(builder: (context) => const FinancialReportsScreen()),
    );
  }

  void _editFinancialReports(UserModel user) {
    // Navigate to the financial reports management screen
    // This screen now handles role-based access and filtering
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const FinancialReportsScreen()),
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
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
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
                              color: Theme.of(
                                context,
                              ).textTheme.bodySmall?.color,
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
            missionId:
                _overrideMissionId ??
                Provider.of<AuthProvider>(
                  context,
                  listen: false,
                ).user?.mission ??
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
        backgroundColor: isError
            ? Colors.red
            : AppColorUtils.AppColors.primaryLight,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                                  color: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.color,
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
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onChanged: (value) =>
                          setModalState(() => discSearch = value),
                    ),
                  ),
                  // Filter chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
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
                          final district = item.district;
                          final status = item.status;
                          final matchesSearch =
                              discSearch.isEmpty ||
                              district.name.toLowerCase().contains(
                                discSearch.toLowerCase(),
                              );
                          final matchesFilter =
                              discFilter == 'all' ||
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
                                        color: Theme.of(
                                          context,
                                        ).textTheme.bodySmall?.color,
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
                                  final district = item.district;
                                  final totalChurches =
                                      item.totalChurchesInDistrict;
                                  final churchesReported =
                                      item.churchesWithTreasurerReports;
                                  final missingReports =
                                      item.missingTreasurerReports;
                                  final hasMissingReports =
                                      item.hasMissingReports;
                                  final status = item.status;
                                  final hasTreasurer = item.hasTreasurer;
                                  final hasBorangB = item.hasBorangB;
                                  final discrepancyPercent =
                                      item.discrepancyPercent;
                                  final difference = item.difference;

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
                                      color: statusColor.withValues(
                                        alpha: 0.05,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: statusColor.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: ExpansionTile(
                                      leading: Icon(
                                        statusIcon,
                                        color: statusColor,
                                      ),
                                      title: Text(
                                        district.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                        ),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                                  : Theme.of(context)
                                                        .colorScheme
                                                        .onSurface
                                                        .withValues(alpha: 0.6),
                                              fontWeight: hasMissingReports
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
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
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Text(
                                                      'Treasurer Report',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 14,
                                                        color: Theme.of(
                                                          context,
                                                        ).colorScheme.onSurface,
                                                      ),
                                                    ),
                                                    const Icon(
                                                      Icons.check_circle,
                                                      color: Colors.green,
                                                      size: 16,
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    const Text('Tithe:'),
                                                    Text(
                                                      'RM ${NumberFormat('#,##0.00').format(item.treasurerTithe)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    const Text('Offerings:'),
                                                    Text(
                                                      'RM ${NumberFormat('#,##0.00').format(item.treasurerOfferings)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    const Text(
                                                      'Total:',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                    Text(
                                                      'RM ${NumberFormat('#,##0.00').format(item.treasurerTotal)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const Divider(height: 24),
                                              ],
                                              if (hasBorangB) ...[
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Text(
                                                      'Borang B Report',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 14,
                                                        color: Theme.of(
                                                          context,
                                                        ).colorScheme.onSurface,
                                                      ),
                                                    ),
                                                    const Icon(
                                                      Icons.check_circle,
                                                      color: Colors.green,
                                                      size: 16,
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    const Text('Tithe:'),
                                                    Text(
                                                      'RM ${NumberFormat('#,##0.00').format(item.borangBTithe)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    const Text('Offerings:'),
                                                    Text(
                                                      'RM ${NumberFormat('#,##0.00').format(item.borangBOfferings)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    const Text(
                                                      'Total:',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                    Text(
                                                      'RM ${NumberFormat('#,##0.00').format(item.borangBTotal)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                              // Show missing reports warning
                                              if (hasMissingReports &&
                                                  missingReports > 0) ...[
                                                const Divider(height: 24),
                                                Container(
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.orange
                                                        .withValues(alpha: 0.1),
                                                    border: Border.all(
                                                      color: Colors.orange
                                                          .withValues(
                                                            alpha: 0.3,
                                                          ),
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Icon(
                                                            Icons.warning_amber,
                                                            color: Colors
                                                                .orange
                                                                .shade700,
                                                            size: 20,
                                                          ),
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          Expanded(
                                                            child: Text(
                                                              'Missing Reports Detected',
                                                              style: TextStyle(
                                                                color: Colors
                                                                    .orange
                                                                    .shade900,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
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
                                                          color: Colors
                                                              .orange
                                                              .shade800,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 8),
                                                      Text(
                                                        'Churches that did NOT report:',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: Colors
                                                              .orange
                                                              .shade900,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      ...() {
                                                        // Get list of churches that didn't report
                                                        final missingChurches =
                                                            item.missingChurches;

                                                        return missingChurches
                                                            .map(
                                                              (
                                                                church,
                                                              ) => Padding(
                                                                padding:
                                                                    const EdgeInsets.only(
                                                                      left: 8,
                                                                      top: 2,
                                                                    ),
                                                                child: Row(
                                                                  children: [
                                                                    Icon(
                                                                      Icons
                                                                          .church,
                                                                      size: 12,
                                                                      color: Colors
                                                                          .orange
                                                                          .shade700,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 4,
                                                                    ),
                                                                    Expanded(
                                                                      child: Text(
                                                                        church
                                                                            .churchName,
                                                                        style: TextStyle(
                                                                          fontSize:
                                                                              11,
                                                                          color: Colors
                                                                              .orange
                                                                              .shade800,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            )
                                                            .toList();
                                                      }(),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        'This may explain the discrepancy between treasurer totals and Borang B.',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontStyle:
                                                              FontStyle.italic,
                                                          color: Colors
                                                              .orange
                                                              .shade700,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              if (!hasTreasurer) ...[
                                                const Divider(height: 24),
                                                Container(
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red.shade50,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons.warning,
                                                        color:
                                                            Colors.red.shade700,
                                                        size: 20,
                                                      ),
                                                      const SizedBox(width: 8),
                                                      const Expanded(
                                                        child: Text(
                                                          'No treasurer reports submitted from any church in this district',
                                                          style: TextStyle(
                                                            color: Colors.red,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              if (!hasBorangB) ...[
                                                Container(
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red.shade50,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons.warning,
                                                        color:
                                                            Colors.red.shade700,
                                                        size: 20,
                                                      ),
                                                      const SizedBox(width: 8),
                                                      const Expanded(
                                                        child: Text(
                                                          'Borang B report not submitted',
                                                          style: TextStyle(
                                                            color: Colors.red,
                                                          ),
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
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.orange
                                                        .withValues(alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    children: [
                                                      const Text(
                                                        'Difference:',
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                      Text(
                                                        'RM ${NumberFormat('#,##0.00').format(difference)} (${discrepancyPercent.toStringAsFixed(1)}%)',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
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
          excel_pkg.CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0),
        );
        cell.value = excel_pkg.TextCellValue(headers[i]);
      }

      // Add data rows
      int rowIndex = 1;
      for (var item in _churchDiscrepancies) {
        final district = item.district;
        final churchCount = item.totalChurchesInDistrict;
        final status = item.status;
        final hasTreasurer = item.hasTreasurer;
        final hasBorangB = item.hasBorangB;

        final row = [
          district.name,
          churchCount,
          _getStatusText(status),
          hasTreasurer ? item.treasurerTithe : 0.0,
          hasTreasurer ? item.treasurerOfferings : 0.0,
          hasTreasurer ? item.treasurerTotal : 0.0,
          hasBorangB ? item.borangBTithe : 0.0,
          hasBorangB ? item.borangBOfferings : 0.0,
          hasBorangB ? item.borangBTotal : 0.0,
          item.difference,
          item.discrepancyPercent,
        ];

        for (var i = 0; i < row.length; i++) {
          final cell = sheet.cell(
            excel_pkg.CellIndex.indexByColumnRow(
              columnIndex: i,
              rowIndex: rowIndex,
            ),
          );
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
