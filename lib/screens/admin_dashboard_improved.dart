import 'package:pastor_report/widgets/admin_cards.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/services/user_management_service.dart';
import 'package:pastor_report/services/department_service.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/region_service.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/screens/admin/church_management_screen.dart';
import 'package:pastor_report/screens/admin/financial_reports_screen.dart';
import 'package:pastor_report/screens/mission_management_screen.dart';
import 'package:pastor_report/screens/union_management_screen.dart';
import 'package:pastor_report/screens/admin/department_template_list_screen.dart';
import 'package:pastor_report/screens/admin/resource_management_screen.dart';
import 'package:pastor_report/screens/admin/mission_license_list_screen.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';
import 'package:pastor_report/widgets/license_status_card.dart';
import 'package:pastor_report/screens/region_management_screen.dart';
import 'package:pastor_report/screens/district_management_screen.dart';
import 'package:pastor_report/screens/department_management_screen.dart';
import 'package:pastor_report/screens/user_management_screen.dart';
import 'package:pastor_report/screens/pending_account_approvals_screen.dart';
import 'package:pastor_report/screens/staff_management_screen.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/screens/admin_utilities_screen.dart';

class ImprovedAdminDashboard extends StatefulWidget {
  const ImprovedAdminDashboard({super.key});

  @override
  State<ImprovedAdminDashboard> createState() => _ImprovedAdminDashboardState();
}

class _ImprovedAdminDashboardState extends State<ImprovedAdminDashboard> {
  final UserManagementService _userService = UserManagementService();
  final DepartmentService _departmentService = DepartmentService();
  final ChurchService _churchService = ChurchService();
  final DistrictService _districtService = DistrictService.instance;
  final RegionService _regionService = RegionService.instance;

  int _totalUsers = 0;
  int _totalDepartments = 0;
  int _totalChurches = 0;
  int _totalDistricts = 0;
  int _totalRegions = 0;
  bool _isLoading = true;

  // Static flags to prevent duplicate data loading across screens
  static bool _churchDataLoaded = false;
  static DateTime? _lastChurchDataLoad;

  // Cache for dashboard statistics to avoid redundant API calls
  static Map<String, dynamic> _statsCache = {};
  static DateTime? _lastStatsCacheTime;

  // Hides the Quick Actions FAB while the list is scrolling down, so it
  // doesn't sit on top of whichever card happens to pass under it, then
  // brings it back on scroll-up or once scrolling stops.
  final ScrollController _scrollController = ScrollController();
  bool _fabVisible = true;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
    _scrollController.addListener(_handleScroll);
    // Mission license listening is centralized in MainScreen, which wraps
    // every dashboard — no need to trigger it here too.
  }

  void _handleScroll() {
    final direction = _scrollController.position.userScrollDirection;
    if (direction == ScrollDirection.reverse && _fabVisible) {
      setState(() => _fabVisible = false);
    } else if (direction == ScrollDirection.forward && !_fabVisible) {
      setState(() => _fabVisible = true);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);

    try {
      // Check if stats were cached recently (within 60 seconds) to prevent excessive API calls
      if (_lastStatsCacheTime != null) {
        final timeSinceLastLoad = DateTime.now().difference(
          _lastStatsCacheTime!,
        );
        if (timeSinceLastLoad.inSeconds < 60) {
          // Use cached values
          _totalUsers = _statsCache['users'] ?? 0;
          _totalDepartments = _statsCache['departments'] ?? 0;
          _totalChurches = _statsCache['churches'] ?? 0;
          _totalDistricts = _statsCache['districts'] ?? 0;
          _totalRegions = _statsCache['regions'] ?? 0;
          setState(() => _isLoading = false);
          return;
        }
      }

      // Load data sequentially to prevent overwhelming Firestore with concurrent queries
      await _loadUserStats();
      await _loadDepartmentStats();
      await _loadChurchStats();
      await _loadDistrictStats();
      await _loadRegionStats();

      // Cache the results
      _statsCache = {
        'users': _totalUsers,
        'departments': _totalDepartments,
        'churches': _totalChurches,
        'districts': _totalDistricts,
        'regions': _totalRegions,
      };
      _lastStatsCacheTime = DateTime.now();
    } catch (e) {
      debugPrint('Error loading admin dashboard data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadUserStats() async {
    try {
      // Use a limit for better performance since we just need the count
      final users = await _userService.getUsers(
        limit: 1000,
      ); // Reasonable limit for count
      _totalUsers = users.length;
    } catch (e) {
      debugPrint('Error loading user stats: $e');
    }
  }

  Future<void> _loadDepartmentStats() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userMission = authProvider.user?.mission;

      final departments = await _departmentService.getDepartments(
        mission: userMission,
      );
      _totalDepartments = departments.length;
      debugPrint(
        '📊 Loaded ${departments.length} departments for mission: $userMission',
      );
    } catch (e) {
      debugPrint('Error loading department stats: $e');
    }
  }

  Future<void> _loadChurchStats() async {
    // Check if church data was loaded recently (within last 30 seconds) to prevent duplicate loading
    if (_churchDataLoaded && _lastChurchDataLoad != null) {
      final timeSinceLastLoad = DateTime.now().difference(_lastChurchDataLoad!);
      if (timeSinceLastLoad.inSeconds < 30) {
        debugPrint(
          '📊 Skipping church stats load - data loaded recently (${timeSinceLastLoad.inSeconds}s ago)',
        );
        return;
      }
    }

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final userMission = user?.mission;

      if (userMission != null && userMission.isNotEmpty) {
        // Use count method instead of loading all documents to improve performance
        final count = await _churchService.getChurchCountByMission(userMission);
        _totalChurches = count;
        debugPrint('📊 Loaded $count churches for mission: $userMission');
      } else {
        // Super admin - get all churches count
        final count = await _churchService.getChurchCountByMission('all');
        _totalChurches = count;
        debugPrint('📊 Loaded $count churches (all missions)');
      }

      // Mark data as loaded
      _churchDataLoaded = true;
      _lastChurchDataLoad = DateTime.now();
    } catch (e) {
      debugPrint('Error loading church stats: $e');
    }
  }

  Future<void> _loadDistrictStats() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final userMission = user?.mission;

      if (userMission != null && userMission.isNotEmpty) {
        // Use count method instead of loading all documents to improve performance
        final count = await _districtService.getDistrictCountByMission(
          userMission,
        );
        _totalDistricts = count;
        debugPrint('📊 Loaded $count districts for mission: $userMission');
      } else {
        // Super admin - get all districts count
        final districts = await _districtService.getAllDistricts();
        _totalDistricts = districts.length;
        debugPrint('📊 Loaded ${districts.length} districts (all missions)');
      }
    } catch (e) {
      debugPrint('Error loading district stats: $e');
    }
  }

  Future<void> _loadRegionStats() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final userMission = user?.mission;

      if (userMission != null && userMission.isNotEmpty) {
        // Use count method instead of loading all documents to improve performance
        final count = await _regionService.getRegionCountByMission(userMission);
        _totalRegions = count;
        debugPrint('📊 Loaded $count regions for mission: $userMission');
      } else {
        // Super admin - get all regions
        final regions = await _regionService.getAllRegions();
        _totalRegions = regions.length;
        debugPrint('📊 Loaded ${regions.length} regions (all missions)');
      }
    } catch (e) {
      debugPrint('Error loading region stats: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.user;

    return NavigationPageSurface(
      pattern: LineBackgroundPattern.admin,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          maxWidth: 1100,
          child: RefreshIndicator(
            onRefresh: _loadDashboardData,
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                _buildModernAppBar(user),
                _buildQuickStats(),
                _buildManagementGrid(),
                _buildRecentActivitySection(user),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
          ),
        ),
        floatingActionButton: navigationActionInset(
          context,
          user?.userRole == UserRole.districtPastor
              ? null
              : AnimatedSlide(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  offset: _fabVisible ? Offset.zero : const Offset(0, 2),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _fabVisible ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: !_fabVisible,
                      child: _buildQuickActionFAB(),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildModernAppBar(UserModel? user) {
    final reports = user?.userRole == UserRole.districtPastor;
    return NavigationPageHeader(
      title: reports ? 'Reports' : 'Administration',
      subtitle: reports
          ? 'Your district reports and reporting tools.'
          : 'Manage your people, organization, and reporting tools.',
      icon: reports
          ? Icons.description_outlined
          : Icons.admin_panel_settings_outlined,
      details: _buildLicenseStatusLine(user),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _loadDashboardData,
        ),
        IconButton(
          icon: const Icon(Icons.settings_outlined),
          tooltip: 'Settings',
          onPressed: () =>
              Navigator.pushNamed(context, AppConstants.routeSettings),
        ),
      ],
    );
  }

  Widget _buildQuickStats() {
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.insights,
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'At a glance',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              ResponsiveCardGrid(
                minCardWidth: 130,
                maxColumns: 5,
                children: [
                  _buildStatCard(
                    'Total Users',
                    _totalUsers.toString(),
                    Icons.people,
                    Colors.blue,
                  ),
                  _buildStatCard(
                    'Departments',
                    _totalDepartments.toString(),
                    Icons.dashboard,
                    Colors.green,
                  ),
                  _buildStatCard(
                    'Regions',
                    _totalRegions.toString(),
                    Icons.map,
                    Colors.purple,
                  ),
                  _buildStatCard(
                    'Districts',
                    _totalDistricts.toString(),
                    Icons.location_city,
                    Colors.indigo,
                  ),
                  _buildStatCard(
                    'Churches',
                    _totalChurches.toString(),
                    Icons.church,
                    Colors.orange,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) => StatisticCard(label: title, value: value, icon: icon, accent: color);

  // Get the visible management tools based on user role
  List<Widget> _getManagementTools(UserModel? user) {
    if (user == null) return [];

    final List<Widget> tools = [];

    // User Management - Only Admin and SuperAdmin
    if (user.canManageUsers()) {
      tools.add(
        _buildManagementCard(
          'User Management',
          'Manage accounts',
          Icons.people,
          Colors.blue,
          () => _navigateToUserManagement(),
        ),
      );
    }

    // Pending Approvals - Admin/SuperAdmin see every pending Google sign-in;
    // Mission Admin sees unclaimed sign-ins (to claim into their own
    // mission) plus any already tagged to their mission.
    if (user.canManageUsers() || user.userRole == UserRole.missionAdmin) {
      tools.add(
        _buildManagementCard(
          'Pending Approvals',
          'Review Google sign-ins awaiting approval',
          Icons.person_add_alt_1,
          Colors.deepOrange,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PendingAccountApprovalsScreen(adminUser: user),
            ),
          ),
        ),
      );
    }

    // Unions - Only Admin and SuperAdmin
    if (user.canManageMissions()) {
      tools.add(
        _buildManagementCard(
          'Unions',
          'Configure unions',
          Icons.account_tree,
          Colors.deepPurple,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const UnionManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Department Report Templates - Admin/SuperAdmin manage the shared
    // defaults; Mission Admin can also reach it for their own mission's
    // Premium-gated custom templates (see DepartmentTemplateListScreen).
    if (user.canManageMissions() || user.userRole == UserRole.missionAdmin) {
      tools.add(
        _buildManagementCard(
          'Department Reports',
          'Configure quarterly report fields',
          Icons.fact_check,
          Colors.teal,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const DepartmentTemplateListScreen(),
            ),
          ),
        ),
      );
    }

    // Mission Resources - Admin/SuperAdmin everywhere, Mission Admin/Editor
    // within their own mission (matches firestore.rules isEditorInMission()).
    if (user.canManageResources()) {
      tools.add(
        _buildManagementCard(
          'Mission Resources',
          'Shared documents, folders & links',
          Icons.folder_open,
          Colors.amber,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const ResourceManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Mission Licenses - Super Admin only (billing is a vendor-side concern)
    if (user.isSuperAdmin) {
      tools.add(
        _buildManagementCard(
          'Mission Licenses',
          'Track plan, status, and billing',
          Icons.verified_outlined,
          Colors.indigo,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const MissionLicenseListScreen(),
            ),
          ),
        ),
      );
    }

    // Missions - Only Admin and SuperAdmin
    if (user.canManageMissions()) {
      tools.add(
        _buildManagementCard(
          'Missions',
          'Configure missions',
          Icons.public,
          Colors.green,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const MissionManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Churches - Admin, SuperAdmin, MissionAdmin, DistrictPastor
    if (user.canManageMissions() ||
        user.userRole == UserRole.missionAdmin ||
        user.userRole == UserRole.districtPastor) {
      tools.add(
        _buildManagementCard(
          'Churches',
          'Church data',
          Icons.church,
          Colors.orange,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const ChurchManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Regions - Admin, SuperAdmin, MissionAdmin
    if (user.canManageMissions() || user.userRole == UserRole.missionAdmin) {
      tools.add(
        _buildManagementCard(
          'Regions',
          'Regional structure',
          Icons.map,
          Colors.purple,
          () => _navigateToRegionManagement(user),
        ),
      );
    } // Staff Management - Admin, SuperAdmin, MissionAdmin, DistrictPastor
    if (user.canManageMissions() ||
        user.userRole == UserRole.missionAdmin ||
        user.userRole == UserRole.districtPastor) {
      tools.add(
        _buildManagementCard(
          'Staff Management',
          'Manage staff by mission',
          Icons.people_outline,
          Colors.amber,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const StaffManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Global Events - Admin, SuperAdmin, MissionAdmin, Director, Officer
    if (user.canManageMissions() ||
        user.userRole == UserRole.missionAdmin ||
        user.userRole == UserRole.director ||
        user.userRole == UserRole.officer) {
      tools.add(
        _buildManagementCard(
          'Global Events',
          'Manage global events',
          Icons.event,
          Colors.purple,
          () => Navigator.pushNamed(context, '/global-events'),
        ),
      );
    }

    // Districts - Admin, SuperAdmin, MissionAdmin, DistrictPastor
    if (user.canManageMissions() ||
        user.userRole == UserRole.missionAdmin ||
        user.userRole == UserRole.districtPastor) {
      tools.add(
        _buildManagementCard(
          'Districts',
          'District management',
          Icons.location_city,
          Colors.indigo,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const DistrictManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Departments - Admin, SuperAdmin, MissionAdmin, Editor
    if (user.canEditDepartmentUrls()) {
      tools.add(
        _buildManagementCard(
          'Departments',
          'Department setup',
          Icons.dashboard,
          Colors.teal,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const DepartmentManagementScreen(),
            ),
          ),
        ),
      );
    }

    // Financial Reports - Admin, SuperAdmin, ChurchTreasurer, DistrictPastor
    if (user.canManageMissions() ||
        user.userRole == UserRole.churchTreasurer ||
        user.userRole == UserRole.districtPastor) {
      tools.add(
        _buildManagementCard(
          'Financial Reports',
          'View analytics',
          Icons.assessment,
          Colors.red,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const FinancialReportsScreen(),
            ),
          ),
        ),
      );
    }

    // Email Domains - Admin, SuperAdmin only
    if (user.canManageUsers()) {
      tools.add(
        _buildManagementCard(
          'Email Domains',
          'Allowed registration domains',
          Icons.domain,
          Colors.indigo,
          () => showDialog(
            context: context,
            builder: (_) => const EmailDomainDialog(),
          ),
        ),
      );
    }

    // Location Requests - Admin, SuperAdmin, MissionAdmin
    if (user.canManageUsers() || user.userRole == UserRole.missionAdmin) {
      tools.add(
        _buildManagementCard(
          'Location Requests',
          'Approve region/district requests',
          Icons.map_outlined,
          Colors.orange,
          () => showDialog(
            context: context,
            builder: (_) => LocationRequestsDialog(
              missionId: user.mission ?? '',
              adminUid: user.uid,
            ),
          ),
        ),
      );
    }

    return tools;
  }

  /// Visible to every signed-in mission member, status only (no amount) —
  /// nothing shows at all if this mission has no license record yet. A
  /// discreet inline line under the header's name, not its own section.
  Widget _buildLicenseStatusLine(UserModel? user) {
    if (user == null || user.mission == null || user.mission!.isEmpty) {
      return const SizedBox.shrink();
    }
    return Consumer<MissionLicenseProvider>(
      builder: (context, licenseProvider, _) {
        final license = licenseProvider.ownLicense;
        if (license == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: LicenseStatusCard(license: license),
        );
      },
    );
  }

  Widget _buildManagementGrid() {
    final tools = _getManagementTools(context.watch<AuthProvider>().user);
    final groups = <String, Set<String>>{
      'People & access': {
        'User Management',
        'Pending Approvals',
        'Email Domains',
      },
      'Reports & resources': {'Department Reports', 'Mission Resources'},
      'Organization': {
        'Unions',
        'Missions',
        'Regions',
        'Districts',
        'Churches',
        'Departments',
        'Location Requests',
      },
    };
    final assigned = groups.values.expand((names) => names).toSet();
    final sections = <String, List<Widget>>{
      for (final group in groups.entries)
        group.key: tools
            .where(
              (tool) =>
                  group.value.contains((tool.key as ValueKey<String>).value),
            )
            .toList(),
      'Settings & utilities': tools
          .where(
            (tool) => !assigned.contains((tool.key as ValueKey<String>).value),
          )
          .toList(),
    };
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final section in sections.entries)
              if (section.value.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  section.key,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                ResponsiveCardGrid(
                  minCardWidth: 280,
                  maxColumns: 3,
                  children: section.value,
                ),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildManagementCard(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) => AdminToolTile(
    key: ValueKey<String>(title),
    title: title,
    subtitle: subtitle,
    icon: icon,
    accent: color,
    onTap: onTap,
  );

  Widget _buildRecentActivitySection(UserModel? user) {
    // A global admin/super admin's query is provably safe with no filter
    // (the rule's isAdmin() bypass doesn't depend on the document), but a
    // mission admin's isn't — the rule can only prove it holds per-document
    // if the query itself is scoped to their mission, otherwise the whole
    // list call is denied.
    Query<Map<String, dynamic>> activityQuery = FirebaseFirestore.instance
        .collection('admin_activity');
    if (user?.isAdmin != true && user?.mission != null) {
      activityQuery = activityQuery.where(
        'missionId',
        isEqualTo: user!.mission,
      );
    }
    activityQuery = activityQuery
        .orderBy('createdAt', descending: true)
        .limit(10);

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.all(16),
        child: ExpansionTile(
          key: const PageStorageKey<String>('admin-recent-activity'),
          initiallyExpanded: true,
          maintainState: true,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(top: 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          shape: const Border(),
          collapsedShape: const Border(),
          backgroundColor: Colors.transparent,
          collapsedBackgroundColor: Colors.transparent,
          textColor: Theme.of(context).colorScheme.onSurface,
          collapsedTextColor: Theme.of(context).colorScheme.onSurface,
          iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
          collapsedIconColor: Theme.of(context).colorScheme.onSurfaceVariant,
          leading: Icon(
            Icons.history,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          title: Text(
            'Recent Activity',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          children: [
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: activityQuery.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _buildActivitySkeleton();
                }
                if (snapshot.hasError) {
                  return Text('Error loading activity: ${snapshot.error}');
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: navigationCardDecoration(context),
                    child: Row(
                      children: [
                        Icon(
                          Icons.inbox,
                          color: Theme.of(
                            context,
                          ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'No recent activity',
                          style: TextStyle(
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Container(
                  decoration: navigationCardDecoration(context),
                  child: ListView.separated(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: docs.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withAlpha(24),
                    ),
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final title = data['title'] as String? ?? 'Activity';
                      final subtitle = data['subtitle'] as String? ?? '';
                      final type = data['type'] as String? ?? 'info';
                      final ts = data['createdAt'];
                      DateTime? createdAt;
                      if (ts is Timestamp) createdAt = ts.toDate();
                      if (ts is String) createdAt = DateTime.tryParse(ts);

                      final iconColor = _activityColor(type);
                      final iconData = _activityIcon(type);
                      final timeText = createdAt != null
                          ? _timeAgo(createdAt)
                          : '';

                      return _buildActivityItem(
                        title,
                        subtitle,
                        iconData,
                        iconColor,
                        timeText,
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _timeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('MMM d').format(dateTime);
  }

  Color _activityColor(String type) {
    switch (type.toLowerCase()) {
      case 'user':
      case 'success':
        return Colors.green;
      case 'department':
      case 'info':
        return Colors.blue;
      case 'church':
      case 'warning':
        return Colors.orange;
      case 'error':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _activityIcon(String type) {
    switch (type.toLowerCase()) {
      case 'user':
        return Icons.person_add;
      case 'department':
        return Icons.add_circle;
      case 'church':
        return Icons.church;
      case 'warning':
        return Icons.warning_amber;
      case 'error':
        return Icons.error_outline;
      default:
        return Icons.notifications;
    }
  }

  Widget _buildActivitySkeleton() {
    return Container(
      decoration: navigationCardDecoration(context),
      child: Column(
        children: List.generate(3, (i) => i)
            .map(
              (_) => const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(backgroundColor: Colors.black12, radius: 14),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SkeletonLine(widthFactor: 0.5),
                          SizedBox(height: 6),
                          _SkeletonLine(widthFactor: 0.8),
                        ],
                      ),
                    ),
                    SizedBox(width: 12),
                    _SkeletonLine(width: 40),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  // Simple skeleton line widget lives below as a separate class

  Widget _buildActivityItem(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    String time,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Text(
            time,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(
                context,
              ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionFAB() {
    return FloatingActionButton.extended(
      backgroundColor: AppColors.primaryLight,
      foregroundColor: Colors.white,
      onPressed: () => _showQuickActionsBottomSheet(),
      icon: const Icon(Icons.add_circle_outline),
      label: const Text('Quick Actions'),
      elevation: 4,
    );
  }

  void _showQuickActionsBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(24),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Quick Actions',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 24),
              ResponsiveCardGrid(
                minCardWidth: 120,
                maxColumns: 3,
                spacing: 16,
                children: [
                  _buildQuickActionButton(
                    'Add User',
                    Icons.person_add,
                    Colors.blue,
                    () => _navigateToUserManagement(),
                  ),
                  _buildQuickActionButton(
                    'Add Church',
                    Icons.church,
                    Colors.orange,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ChurchManagementScreen(),
                      ),
                    ),
                  ),
                  _buildQuickActionButton(
                    'Missions',
                    Icons.public,
                    Colors.purple,
                    () => Navigator.pushNamed(
                      context,
                      AppConstants.routeMissionManagement,
                    ),
                  ),
                  _buildQuickActionButton(
                    'Unions',
                    Icons.account_tree,
                    Colors.deepPurple,
                    () => Navigator.pushNamed(
                      context,
                      AppConstants.routeUnionManagement,
                    ),
                  ),
                  _buildQuickActionButton(
                    'Dept Reports',
                    Icons.fact_check,
                    Colors.teal,
                    () => Navigator.pushNamed(
                      context,
                      AppConstants.routeDepartmentTemplates,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionButton(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _navigateToUserManagement() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const UserManagementScreen()),
    );
  }

  void _navigateToRegionManagement(UserModel user) {
    // For mission admin, use their assigned mission
    if (user.userRole == UserRole.missionAdmin && user.mission != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => RegionManagementScreen(
            missionId: user.mission!,
            missionName: MissionService().getMissionNameById(user.mission),
          ),
        ),
      );
      return;
    }

    // For super admin and admin, show mission selection
    _showMissionSelectionDialog();
  }

  void _showMissionSelectionDialog() async {
    try {
      final missions = await MissionService.instance.getAllMissions();

      if (!mounted) return;

      if (missions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No missions found. Please create a mission first.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final selectedMission = await showModalBottomSheet<Mission>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        ),
        builder: (context) => Container(
          constraints: const BoxConstraints(maxHeight: 600),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.public, color: Colors.green[700]),
                        const SizedBox(width: 12),
                        Text(
                          'Select Mission',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Choose a mission to manage its regions',
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
              // Mission list
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: missions.length,
                  itemBuilder: (context, index) {
                    final mission = missions[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.green[100],
                        child: Icon(Icons.public, color: Colors.green[700]),
                      ),
                      title: Text(mission.name),
                      subtitle: Text('ID: ${mission.id}'),
                      onTap: () => Navigator.pop(context, mission),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      );

      if (selectedMission != null && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => RegionManagementScreen(
              missionId: selectedMission.id,
              missionName: selectedMission.name,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading missions: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

class _SkeletonLine extends StatelessWidget {
  final double? width;
  final double widthFactor;
  const _SkeletonLine({this.width, this.widthFactor = 1});

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: width != null ? null : widthFactor,
      child: Container(
        width: width,
        height: 10,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}
