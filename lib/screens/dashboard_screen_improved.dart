import 'package:pastor_report/widgets/icon_pattern_card.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';
import 'package:pastor_report/widgets/license_status_card.dart';
import 'package:pastor_report/widgets/account_avatar.dart';
import 'package:pastor_report/widgets/logout_confirmation_sheet.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:pastor_report/models/department_model.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/models/todo_model.dart';
import 'package:pastor_report/models/appointment_model.dart';
import 'package:pastor_report/models/event_model.dart';
import 'package:pastor_report/models/activity_model.dart';
import 'package:pastor_report/models/borang_b_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/services/optimized_data_service.dart';
import 'package:pastor_report/services/todo_storage_service.dart';
import 'package:pastor_report/services/appointment_storage_service.dart';
import 'package:pastor_report/services/event_service.dart';
import 'package:pastor_report/services/activity_storage_service.dart';
import 'package:pastor_report/services/borang_b_firestore_service.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/staff_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/profile_picture_service.dart';
import 'package:pastor_report/screens/admin/department_template_list_screen.dart';
import 'package:pastor_report/screens/admin/resource_management_screen.dart';
import 'package:pastor_report/screens/all_pastor_reports_screen.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/utils/theme_colors.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/services.dart';

class ImprovedDashboardScreen extends StatefulWidget {
  const ImprovedDashboardScreen({super.key});

  @override
  State<ImprovedDashboardScreen> createState() =>
      _ImprovedDashboardScreenState();
}

class _ImprovedDashboardScreenState extends State<ImprovedDashboardScreen> {
  final TextEditingController _todoController = TextEditingController();
  final TextEditingController _activityController = TextEditingController();
  final TextEditingController _mileageController = TextEditingController(
    text: '0',
  );
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _showQuickActions = false;
  String _quickActionTab = 'activity'; // 'activity' or 'todo'
  int _selectedTodoPriority = 1; // 0: Low, 1: Medium, 2: High
  DateTime _selectedActivityDate = DateTime.now();
  String _selectedActivityType = 'Other';
  String? _profilePicturePath;

  // Cache for department data to prevent multiple API calls
  static final Map<String, List<Department>> _departmentCache = {};
  static final Map<String, DateTime> _departmentCacheTime = {};
  static const Duration _cacheDuration = Duration(minutes: 5);

  // Cache for other frequently accessed data
  static final Map<String, Object> _generalCache = {};
  static final Map<String, DateTime> _generalCacheTime = {};

  // Cached futures to prevent recreation on rebuilds
  Future<List<Todo>>? _cachedTodosFuture;
  Future<List<dynamic>>? _cachedAppointmentsFuture;
  DateTime? _lastTodosLoad;
  DateTime? _lastAppointmentsLoad;
  static const Duration _futureCacheDuration = Duration(minutes: 1);

  // Drives the pinned header's frosted scrim: 0 when fully expanded, 1 once
  // scrolled past _headerCollapseRange, so the collapsed toolbar's icons
  // keep a legible backdrop instead of sitting directly on scrolled cards.
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _headerBlur = ValueNotifier<double>(0.0);
  static const double _headerCollapseRange = 110.0;

  @override
  void initState() {
    super.initState();
    _loadProfilePicture();
    _scrollController.addListener(_handleHeaderScroll);
    // Mission license listening is centralized in MainScreen, which wraps
    // every dashboard — no need to trigger it here too.
  }

  void _handleHeaderScroll() {
    final progress = (_scrollController.offset / _headerCollapseRange).clamp(
      0.0,
      1.0,
    );
    if (_headerBlur.value != progress) {
      _headerBlur.value = progress;
    }
  }

  // Load profile picture from local storage
  Future<void> _loadProfilePicture() async {
    final path = await ProfilePictureService.instance.getProfilePicturePath();
    if (mounted) {
      setState(() {
        _profilePicturePath = path;
      });
    }
  }

  @override
  void dispose() {
    _todoController.dispose();
    _activityController.dispose();
    _mileageController.dispose();
    _locationController.dispose();
    _noteController.dispose();
    _scrollController.removeListener(_handleHeaderScroll);
    _scrollController.dispose();
    _headerBlur.dispose();
    super.dispose();
  }

  static const double _maxDashboardWidth = 1100.0;

  Widget _constrainContent(Widget child) {
    final width = MediaQuery.of(context).size.width;
    if (width <= 900) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxDashboardWidth),
        child: child,
      ),
    );
  }

  Stream<List<Department>> _getDepartmentsStream(String missionIdOrName) {
    // Accept either mission ID or mission name
    // Only log when actually needed for debugging
    // print('Dashboard: Fetching departments for mission: $missionIdOrName');

    // Special case handling for known problematic IDs
    if (missionIdOrName == '4LFC9isp22H7Og1FHBm6') {
      // Only log when actually needed for debugging
      // print(
      //     'Dashboard: Using special handling for known ID: $missionIdOrName -> Sabah Mission');
      // For this specific ID, we know it should be "Sabah Mission"
    }

    return OptimizedDataService.instance.streamDepartmentsByMissionId(
      missionIdOrName,
    );
  }

  /// Visible to every signed-in mission member, status only (no amount) —
  /// nothing shows at all if this mission has no license record yet. A
  /// discreet inline line under the header's name/role, not its own section.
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
          child: LicenseStatusCard(
            license: license,
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.user;
    final isAuthenticated = authProvider.isAuthenticated;

    // An unauthenticated user has no business on this tab — send them to the
    // one real sign-in screen instead of showing a second, duplicate one here.
    if (!isAuthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            AppConstants.routeWelcome,
            (route) => false,
          );
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: LineThemeBackground(
        emphasized: true,
        child: WebWrapper(
          maxWidth: _maxDashboardWidth,
          child: CustomScrollView(
            controller: _scrollController,
            slivers: [
              // Transparent header shares the body’s continuous background
              _buildModernAppBar(user),

              // Onboarding incomplete banner
              if (user != null && !user.onboardingCompleted)
                SliverToBoxAdapter(
                  child: _constrainContent(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Card(
                        color: Colors.orange.shade50,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.orange.shade300),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: Colors.orange.shade700,
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Your profile setup is incomplete.',
                                  style: TextStyle(fontWeight: FontWeight.w500),
                                ),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppConstants.routeOnboarding,
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.orange.shade800,
                                ),
                                child: const Text('Complete Setup'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Quick Stats Overview
              _buildQuickStats(user),

              // Quick Actions (Combined Activity + Todo)
              _buildQuickActionsSection(user),

              // Upcoming Items Section (Todos + Appointments)
              _buildUpcomingSection(),

              // Departments Section
              _buildDepartmentsSection(user),

              // Recent Activities - personal ministry activity log, not
              // relevant to Mission Admin, who manages the mission rather than
              // logging their own pastoral activities.
              if (user == null || !user.isMissionAdmin)
                _buildRecentActivitiesSection(),

              // Bottom Padding
              SliverToBoxAdapter(
                child: SizedBox(
                  height: (MediaQuery.paddingOf(context).bottom + 16).clamp(
                    80.0,
                    double.infinity,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _cardBlue = Color(0xFF5884B8);
  static const _cardAmber = Color(0xFFBA8A45);
  static const _cardMint = Color(0xFF428F82);
  static const _cardLavender = Color(0xFF8B78AA);
  static const _cardRose = Color(0xFFB67588);

  Decoration _dashboardCardDecoration({
    Color? accent,
    double radius = 20,
    required IconData icon,
  }) => iconPatternCardDecoration(
    context,
    icon: icon,
    accent: accent,
    radius: radius,
  );

  Widget _buildModernAppBar(UserModel? user) {
    final colors = Theme.of(context).colorScheme;
    // The pinned toolbar (back/logout/settings icons) needs a solid-enough
    // backdrop once a card has scrolled all the way up behind it, otherwise
    // the icons sit directly on top of that card's text. _headerBlur fades
    // this tint in only once the header has mostly collapsed, so the fully
    // expanded header still blends into LineThemeBackground as before.
    return ValueListenableBuilder<double>(
      valueListenable: _headerBlur,
      builder: (context, t, _) => _buildModernAppBarContent(user, colors, t),
    );
  }

  Widget _buildModernAppBarContent(
    UserModel? user,
    ColorScheme colors,
    double headerBlur,
  ) {
    return SliverAppBar(
      expandedHeight:
          184, // Increased to fit the license status line under the role badge
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: Color.lerp(
        Colors.transparent,
        Theme.of(context).scaffoldBackgroundColor.withAlpha(235),
        headerBlur,
      ),
      scrolledUnderElevation: 0,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      actions: [
        if (user != null) ...[
          IconButton(
            icon: Icon(Icons.logout, color: colors.onSurface),
            onPressed: () async {
              final confirmed = await showLogoutConfirmationSheet(context);

              if (confirmed == true && mounted) {
                final authProvider = Provider.of<AuthProvider>(
                  context,
                  listen: false,
                );
                await authProvider.signOut();

                if (mounted) {
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppConstants.routeWelcome,
                    (route) => false,
                  );
                }
              }
            },
            tooltip: 'Sign out',
          ),
          IconButton(
            icon: Icon(Icons.settings_outlined, color: colors.onSurface),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
            tooltip: 'Settings',
          ),
        ],
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (user != null) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Welcome back,',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user.displayName,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: colors.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 6),
                            _buildRoleBadge(user),
                            _buildLicenseStatusLine(user),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AccountAvatar(
                        displayName: user.displayName,
                        photoUrl: context.read<AuthProvider>().googlePhotoUrl,
                        fallbackImage: _profilePicturePath != null
                            ? FileImage(File(_profilePicturePath!))
                            : null,
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    'PastorPro',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Church Management System',
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleBadge(UserModel user) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _getRoleColor(user).withAlpha(20),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_getRoleIcon(user), size: 14, color: context.colors.primary),
          const SizedBox(width: 6),
          Text(
            user.displayRole.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: context.colors.primary,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStats(UserModel? user) {
    return SliverToBoxAdapter(
      child: _constrainContent(
        Padding(
          padding: const EdgeInsets.all(16),
          child: FutureBuilder<Map<String, int>>(
            future: _getQuickStats(user),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const SizedBox.shrink();
              }

              final stats = snapshot.data!;
              return ResponsiveCardGrid(
                minCardWidth: 130,
                maxColumns: 3,
                children: [
                  _buildStatCard(
                    'Pending Todos',
                    stats['todos'] ?? 0,
                    Icons.check_circle_outline,
                    _cardBlue,
                  ),
                  _buildStatCard(
                    'Events',
                    stats['appointments'] ?? 0,
                    Icons.event,
                    _cardAmber,
                  ),
                  _buildStatCard(
                    'Activities',
                    stats['activities'] ?? 0,
                    Icons.assignment,
                    _cardMint,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, int count, IconData icon, Color color) =>
      StatisticCard(
        label: label,
        value: count.toString(),
        icon: icon,
        accent: color,
        valueFontSize: 32,
      );

  // Quick Actions Section (Combined Activity + Todo)
  Widget _buildQuickActionsSection(UserModel? user) {
    return SliverToBoxAdapter(
      child: _constrainContent(
        Column(
          children: [
            // Quick Actions (personal activity/todo logging) - not relevant to
            // Mission Admin, who manages the mission rather than logging their
            // own ministry activities.
            if (user == null || !user.isMissionAdmin)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Card(
                  color: Color.alphaBlend(
                    _cardLavender.withAlpha(55),
                    Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF17333F)
                        : const Color(0xFFE8F0F2),
                  ).withAlpha(210),
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: context.colors.primary.withAlpha(32),
                      width: 1,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: _dashboardCardDecoration(
                      accent: _cardLavender,
                      icon: Icons.dashboard_customize_outlined,
                      radius: 16,
                    ),
                    child: Column(
                      children: [
                        InkWell(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                            bottom: Radius.circular(16),
                          ),
                          onTap: () {
                            setState(() {
                              _showQuickActions = !_showQuickActions;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: context.colors.withAlpha(
                                      context.colors.primary,
                                      0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    Icons.dashboard_customize,
                                    size: 32,
                                    color: context.colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Quick Actions',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _showQuickActions
                                            ? 'Tap to collapse'
                                            : 'Tap to add activities or todos',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: context.colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  _showQuickActions
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                  size: 24,
                                  color: context.colors.emptyStateIcon,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showQuickActions)
                          Container(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Divider(),
                                const SizedBox(height: 12),

                                // Tab Selector - Responsive
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    if (constraints.maxWidth > 800) {
                                      // On desktop, use horizontal layout with more padding
                                      return Row(
                                        children: [
                                          Expanded(
                                            child: _buildTabButton(
                                              'Activity',
                                              Icons.event_note,
                                              'activity',
                                              Colors.green,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _buildTabButton(
                                              'Todo',
                                              Icons.check_circle_outline,
                                              'todo',
                                              Colors.blue,
                                            ),
                                          ),
                                        ],
                                      );
                                    } else {
                                      // On mobile, use vertical layout to save space
                                      return Column(
                                        children: [
                                          _buildTabButton(
                                            'Activity',
                                            Icons.event_note,
                                            'activity',
                                            Colors.green,
                                          ),
                                          const SizedBox(height: 12),
                                          _buildTabButton(
                                            'Todo',
                                            Icons.check_circle_outline,
                                            'todo',
                                            Colors.blue,
                                          ),
                                        ],
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 16),

                                // Show Activity Form or Todo Form based on selected tab
                                if (_quickActionTab == 'activity')
                                  ..._buildActivityForm(),
                                if (_quickActionTab == 'todo')
                                  ..._buildTodoForm(),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            // Borang B Card - Visible to regular users for creating their own reports
            // Super admins and ministerial secretaries can access all reports via the list screen
            // Not relevant to Mission Admin, who manages the mission rather than submitting their own report
            if (user != null) ...[
              if (!user.isMissionAdmin)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 104),
                    child: _buildBorangBCard(),
                  ),
                ),
              // Ministerial Secretary: View All Reports Card
              if (user.canAccessBorangBReports)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 104),
                    child: _buildAllBorangBReportsCard(),
                  ),
                ),
            ],
            // My Ministry Card - not relevant to Mission Admin/Admin, who
            // already have their own mission-wide views elsewhere
            if (user != null && !user.isMissionAdmin && !user.isAdmin)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: _buildMyMinistryCard(),
                ),
              ),
            // Quarterly Department Reports Card - District Pastors and admins
            if (user != null && user.canAccessDepartmentReports)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: _buildQuarterlyReportsCard(),
                ),
              ),
            // Mission-wide Department Reports Summary - Mission Admins and above
            if (user != null &&
                (user.isMissionAdmin || user.canManageMissions()))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: _buildMissionDepartmentReportsCard(),
                ),
              ),
            // Pastor Reports - mission-wide activity reports, Mission Admins and above
            if (user != null &&
                (user.isMissionAdmin || user.canManageMissions()))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: _buildPastorReportsCard(),
                ),
              ),
            // Mission Resources - shared documents/folders/links, same roles
            // as firestore.rules isEditorInMission() (Admin, Mission Admin, Editor)
            if (user != null && user.canManageResources())
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: _buildMissionResourcesCard(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Tab Button for Quick Actions
  Widget _buildTabButton(
    String label,
    IconData icon,
    String tabValue,
    Color color,
  ) {
    final isSelected = _quickActionTab == tabValue;
    return InkWell(
      onTap: () {
        setState(() {
          _quickActionTab = tabValue;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? color : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color, width: 2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: isSelected ? Colors.white : color),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : color,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Build Activity Form - DUPLICATE REMOVED, KEPT ONLY BELOW

  // Build Todo Form - DUPLICATE REMOVED, KEPT ONLY BELOW

  List<Widget> _buildActivityForm() {
    return [
      // Section Header
      Text(
        'Activity Information',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Colors.green.shade800,
        ),
      ),
      const SizedBox(height: 12),

      // Date Picker
      InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: _selectedActivityDate,
            firstDate: DateTime(2020),
            lastDate: DateTime.now().add(const Duration(days: 1)),
          );
          if (picked != null) {
            setState(() => _selectedActivityDate = picked);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: context.colors.outline),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today,
                size: 18,
                color: Colors.green.shade700,
              ),
              const SizedBox(width: 8),
              Text(
                'Date: ${DateFormat('MMM dd, yyyy').format(_selectedActivityDate)}',
                style: const TextStyle(fontSize: 14),
              ),
              const Spacer(),
              const Icon(Icons.arrow_drop_down, size: 20),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),

      // Activity Type + Details combined
      Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          border: Border.all(color: context.colors.outline),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(8),
            topRight: Radius.circular(8),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: _selectedActivityType,
            onChanged: (String? newValue) {
              if (newValue != null) {
                setState(() {
                  _selectedActivityType = newValue;
                  if (newValue != 'Other') {
                    _activityController.text =
                        {
                          'Visitation': 'Visitation to ',
                          'Bible Study': 'Bible Study on ',
                          'Prayer Meeting': 'Prayer Meeting with ',
                          'Wedding': 'Wedding of ',
                          'Funeral': 'Funeral service for ',
                          'Counseling': 'Counseling session with ',
                        }[newValue] ??
                        '';
                    _activityController.selection = TextSelection.fromPosition(
                      TextPosition(offset: _activityController.text.length),
                    );
                  } else {
                    _activityController.clear();
                  }
                });
              }
            },
            items:
                [
                  'Visitation',
                  'Bible Study',
                  'Prayer Meeting',
                  'Wedding',
                  'Funeral',
                  'Counseling',
                  'Other',
                ].map<DropdownMenuItem<String>>((String type) {
                  return DropdownMenuItem<String>(
                    value: type,
                    child: Row(
                      children: [
                        _getActivityTypeIcon(type),
                        const SizedBox(width: 8),
                        Text(type, style: const TextStyle(fontSize: 14)),
                      ],
                    ),
                  );
                }).toList(),
          ),
        ),
      ),
      Container(
        decoration: BoxDecoration(
          border: Border.all(color: context.colors.outline),
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(8),
            bottomRight: Radius.circular(8),
          ),
        ),
        child: TextField(
          controller: _activityController,
          autofocus: false,
          decoration: InputDecoration(
            hintText: _selectedActivityType == 'Other'
                ? 'Enter your activity'
                : 'Details about ${_selectedActivityType.toLowerCase()}',
            border: InputBorder.none,
            contentPadding: const EdgeInsets.all(12),
          ),
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
        ),
      ),
      const SizedBox(height: 16),

      // Additional Details Header
      Text(
        'Additional Details',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Colors.green.shade800,
        ),
      ),
      const SizedBox(height: 12),

      // Mileage + Location - Responsive
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            // On desktop, use side-by-side layout
            return Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _mileageController,
                    autofocus: false,
                    decoration: InputDecoration(
                      labelText: 'Mileage (km)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+\.?\d{0,2}'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _locationController,
                    autofocus: false,
                    decoration: InputDecoration(
                      labelText: 'Location (Optional)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
              ],
            );
          } else {
            // On mobile, stack vertically to save horizontal space
            return Column(
              children: [
                TextField(
                  controller: _mileageController,
                  autofocus: false,
                  decoration: InputDecoration(
                    labelText: 'Mileage (km)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d+\.?\d{0,2}'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _locationController,
                  autofocus: false,
                  decoration: InputDecoration(
                    labelText: 'Location (Optional)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
              ],
            );
          }
        },
      ),
      const SizedBox(height: 12),

      // Notes
      TextField(
        controller: _noteController,
        autofocus: false,
        decoration: InputDecoration(
          labelText: 'Notes (Optional)',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
        maxLines: 2,
      ),
      const SizedBox(height: 12),

      // Buttons - Responsive
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            // On desktop, place buttons side by side
            return Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _saveActivityInline,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Activity'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/activities'),
                    icon: const Icon(Icons.list),
                    label: const Text('View All'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.green.shade700,
                      side: BorderSide(color: Colors.green.shade700),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            );
          } else {
            // On mobile, stack vertically to save space
            return Column(
              children: [
                SizedBox(
                  width: double.infinity, // Full width button
                  child: ElevatedButton.icon(
                    onPressed: _saveActivityInline,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Activity'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity, // Full width button
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/activities'),
                    icon: const Icon(Icons.list),
                    label: const Text('View All'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.green.shade700,
                      side: BorderSide(color: Colors.green.shade700),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
        },
      ),
    ];
  }

  // Build Todo Form
  List<Widget> _buildTodoForm() {
    return [
      // Section Header
      Text(
        'Todo Details',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Colors.blue.shade800,
        ),
      ),
      const SizedBox(height: 12),

      // Todo input
      TextField(
        controller: _todoController,
        autofocus: false,
        decoration: InputDecoration(
          hintText: 'Enter your todo item',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
      ),
      const SizedBox(height: 12),

      // Priority
      Row(
        children: [
          Text(
            'Priority:',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: context.colors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: _buildInlinePriorityChip('Low', 0, Colors.green)),
          const SizedBox(width: 8),
          Expanded(child: _buildInlinePriorityChip('Medium', 1, Colors.orange)),
          const SizedBox(width: 8),
          Expanded(child: _buildInlinePriorityChip('High', 2, Colors.red)),
        ],
      ),
      const SizedBox(height: 12),

      // Buttons - Responsive
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            // On desktop, place buttons side by side
            return Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _saveTodoInline,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Todo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pushNamed(context, '/todos'),
                    icon: const Icon(Icons.checklist),
                    label: const Text('View All'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue.shade700,
                      side: BorderSide(color: Colors.blue.shade700),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            );
          } else {
            // On mobile, stack vertically to save space
            return Column(
              children: [
                SizedBox(
                  width: double.infinity, // Full width button
                  child: ElevatedButton.icon(
                    onPressed: _saveTodoInline,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Todo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity, // Full width button
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pushNamed(context, '/todos'),
                    icon: const Icon(Icons.checklist),
                    label: const Text('View All'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue.shade700,
                      side: BorderSide(color: Colors.blue.shade700),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
        },
      ),
    ];
  }

  Widget _buildUpcomingSection() {
    return SliverToBoxAdapter(
      child: _constrainContent(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Upcoming',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/calendar'),
                    child: const Text('View All'),
                  ),
                ],
              ),
            ),
            _buildUpcomingCards(),
          ],
        ),
      ),
    );
  }

  Widget _buildUpcomingCards() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 1024) {
            // Desktop: Grid layout
            return SizedBox(
              height: 250, // Slightly taller for desktop
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 1.8, // Adjust as needed
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                ),
                itemCount: 2,
                itemBuilder: (context, index) {
                  return index == 0
                      ? _buildTodosCard()
                      : _buildAppointmentsCard();
                },
              ),
            );
          } else {
            // Mobile: Row layout
            return SizedBox(
              height: 200,
              child: Row(
                children: [
                  Expanded(child: _buildTodosCard()),
                  const SizedBox(width: 12),
                  Expanded(child: _buildAppointmentsCard()),
                ],
              ),
            );
          }
        },
      ),
    );
  }

  Widget _buildTodosCard() {
    // Use cached future to prevent recreation on rebuild
    final now = DateTime.now();
    if (_cachedTodosFuture == null ||
        _lastTodosLoad == null ||
        now.difference(_lastTodosLoad!) > _futureCacheDuration) {
      _cachedTodosFuture = TodoStorageService.instance.getTodos();
      _lastTodosLoad = now;
    }

    return FutureBuilder<List<Todo>>(
      future: _cachedTodosFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: _dashboardCardDecoration(
              accent: _cardBlue,
              icon: Icons.check_circle_outline,
            ),
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        context.colors.primary,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Loading todos...',
                      style: TextStyle(
                        color: context.colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final incompleteTodos = snapshot.data!
            .where((t) => !t.isCompleted)
            .take(3)
            .toList();

        return GestureDetector(
          onTap: () => Navigator.pushNamed(context, '/todos'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: _dashboardCardDecoration(
              accent: _cardBlue,
              icon: Icons.check_circle_outline,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: _getIconColor(_cardBlue),
                      size: 28,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _cardBlue.withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${incompleteTodos.length}',
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Pending Todos',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: incompleteTodos.isEmpty
                      ? Center(
                          child: Text(
                            'No pending todos',
                            style: TextStyle(
                              color: context.colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: incompleteTodos.length,
                          itemBuilder: (context, index) {
                            final todo = incompleteTodos[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    todo.priority == 2
                                        ? Icons.priority_high
                                        : Icons.circle,
                                    size: 12,
                                    color: context.colors.textPrimary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      todo.content,
                                      style: TextStyle(
                                        color: context.colors.textPrimary,
                                        fontSize: 12,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAppointmentsCard() {
    // Use cached future to prevent recreation on rebuild
    final now = DateTime.now();
    if (_cachedAppointmentsFuture == null ||
        _lastAppointmentsLoad == null ||
        now.difference(_lastAppointmentsLoad!) > _futureCacheDuration) {
      _cachedAppointmentsFuture = Future.wait([
        AppointmentStorageService.instance.getAppointments(),
        EventService.instance.getLocalEvents(),
      ]);
      _lastAppointmentsLoad = now;
    }

    return FutureBuilder<List<dynamic>>(
      future: _cachedAppointmentsFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: _dashboardCardDecoration(
              accent: _cardAmber,
              icon: Icons.calendar_today_outlined,
            ),
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        context.colors.primary,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Loading events...',
                      style: TextStyle(
                        color: context.colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final appointments = snapshot.data![0] as List<Appointment>;
        final events = snapshot.data![1] as List<Event>;

        // Combine appointments and events
        final upcomingAppointments = appointments
            .where((a) => a.dateTime.isAfter(DateTime.now()))
            .map(
              (a) => {'type': 'appointment', 'data': a, 'dateTime': a.dateTime},
            )
            .toList();

        final upcomingEvents = events
            .where((e) => e.startDate.isAfter(DateTime.now()))
            .map((e) => {'type': 'event', 'data': e, 'dateTime': e.startDate})
            .toList();

        final upcoming = [...upcomingAppointments, ...upcomingEvents]
          ..sort(
            (a, b) => (a['dateTime'] as DateTime).compareTo(
              b['dateTime'] as DateTime,
            ),
          );

        final displayItems = upcoming.take(3).toList();

        return GestureDetector(
          onTap: () => Navigator.pushNamed(context, '/calendar'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: _dashboardCardDecoration(
              accent: _cardAmber,
              icon: Icons.calendar_today_outlined,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      Icons.calendar_today,
                      color: _getIconColor(_cardAmber),
                      size: 28,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _cardAmber.withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${displayItems.length}',
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Events & Appointments',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: displayItems.isEmpty
                      ? Center(
                          child: Text(
                            'No upcoming events',
                            style: TextStyle(
                              color: context.colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: displayItems.length,
                          itemBuilder: (context, index) {
                            final item = displayItems[index];
                            final isEvent = item['type'] == 'event';
                            final title = isEvent
                                ? (item['data'] as Event).title
                                : (item['data'] as Appointment).title;
                            final dateTime = item['dateTime'] as DateTime;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    isEvent
                                        ? Icons.event
                                        : Icons.calendar_today,
                                    size: 12,
                                    color: context.colors.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: TextStyle(
                                            color: context.colors.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          DateFormat(
                                            'MMM dd, hh:mm a',
                                          ).format(dateTime),
                                          style: TextStyle(
                                            color: context.colors.textSecondary,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBorangBCard() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProvider.user?.uid ?? '';

    return FutureBuilder<BorangBData?>(
      future: BorangBFirestoreService.instance.getReportByUserAndMonth(
        userId,
        DateTime.now().year,
        DateTime.now().month,
      ),
      builder: (context, snapshot) {
        final hasReport = snapshot.hasData && snapshot.data != null;

        return GestureDetector(
          onTap: () => Navigator.pushNamed(context, '/borang-b-list'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: _dashboardCardDecoration(
              accent: _cardMint,
              icon: Icons.description_outlined,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _cardMint.withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.assignment,
                    color: _getIconColor(_cardMint),
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Borang B - Monthly Report',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hasReport
                            ? 'Tap to view/edit report'
                            : 'Tap to create this month\'s report',
                        style: TextStyle(
                          color: context.colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  hasReport ? Icons.check_circle : Icons.add_circle_outline,
                  color: _getIconColor(_cardMint),
                  size: 28,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAllBorangBReportsCard() {
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, '/all-borang-b-reports'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _dashboardCardDecoration(
          accent: _cardAmber,
          icon: Icons.summarize_outlined,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _cardAmber.withAlpha(30),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.library_books,
                color: _getIconColor(_cardAmber),
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'All Borang B Reports',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'View all submitted reports',
                    style: TextStyle(
                      color: context.colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: _getIconColor(_cardAmber),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyMinistryCard() {
    final authProvider = context.read<AuthProvider>();
    final userId = authProvider.user?.uid ?? '';
    final userMission = authProvider.user?.mission;
    final userDistrict = authProvider.user?.district;

    return StreamBuilder<List<dynamic>>(
      stream: userMission != null && userMission.isNotEmpty
          ? StaffService.instance.streamStaffByMission(userMission)
          : Stream.value([]),
      builder: (context, staffSnapshot) {
        final staffCount = staffSnapshot.data?.length ?? 0;

        return FutureBuilder<List<Church>>(
          future: userDistrict != null && userDistrict.isNotEmpty
              ? ChurchService.instance.getChurchesByDistrict(userDistrict)
              : Future.value([]),
          builder: (context, churchSnapshot) {
            final churchCount = churchSnapshot.data?.length ?? 0;

            return GestureDetector(
              onTap: () => Navigator.pushNamed(context, '/my-ministry'),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: _dashboardCardDecoration(
                  accent: _cardLavender,
                  icon: Icons.groups_outlined,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _cardLavender.withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.church,
                        color: _getIconColor(_cardLavender),
                        size: 32,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'My Ministry',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: context.colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$churchCount ${churchCount == 1 ? 'Church' : 'Churches'} • $staffCount ${staffCount == 1 ? 'Staff' : 'Staff'}',
                            style: TextStyle(
                              color: context.colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      color: _getIconColor(_cardLavender),
                      size: 20,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildQuarterlyReportsCard() {
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, '/quarterly-reports'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _dashboardCardDecoration(
          accent: _cardMint,
          icon: Icons.assessment_outlined,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _cardMint.withAlpha(30),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.assignment_outlined,
                color: _getIconColor(_cardMint),
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Quarterly Department Reports',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Kanak-Kanak & Penatalayanan',
                    style: TextStyle(
                      color: context.colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: _getIconColor(_cardMint),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// Mission-wide, read-only browser for quarterly department reports —
  /// distinct from [_buildQuarterlyReportsCard], which opens the District
  /// Pastor's own fill-in form and needs a district, not a mission, scope.
  Widget _buildMissionDepartmentReportsCard() {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DepartmentTemplateListScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _dashboardCardDecoration(
          accent: _cardBlue,
          icon: Icons.fact_check_outlined,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _cardBlue.withAlpha(30),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.fact_check,
                color: _getIconColor(_cardBlue),
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Department Reports Summary',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Browse submissions across your mission',
                    style: TextStyle(
                      color: context.colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: _getIconColor(_cardBlue),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPastorReportsCard() {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AllPastorReportsScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _dashboardCardDecoration(
          accent: _cardRose,
          icon: Icons.description_outlined,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _cardRose.withAlpha(30),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.people_alt,
                color: _getIconColor(_cardRose),
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Pastor Reports',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Browse activity reports across your mission',
                    style: TextStyle(
                      color: context.colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: _getIconColor(_cardRose),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMissionResourcesCard() {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ResourceManagementScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _dashboardCardDecoration(
          accent: _cardLavender,
          icon: Icons.folder_open_outlined,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _cardLavender.withAlpha(30),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.folder_open,
                color: _getIconColor(_cardLavender),
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Mission Resources',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Shared documents, folders & training links',
                    style: TextStyle(
                      color: context.colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: _getIconColor(_cardLavender),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDepartmentsSection(UserModel? user) {
    final missionName = user?.mission != null
        ? MissionService().getMissionNameById(user!.mission)
        : 'All Missions';

    return SliverToBoxAdapter(
      child: _constrainContent(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Modern header with gradient background
            Container(
              margin: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              padding: const EdgeInsets.all(16),
              decoration: _dashboardCardDecoration(
                accent: _cardBlue,
                icon: Icons.dashboard_outlined,
              ),
              child: Row(
                children: [
                  // Icon
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _cardBlue.withAlpha(30),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.dashboard,
                      color: _getIconColor(_cardBlue),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Text
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Departments',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.business,
                              size: 14,
                              color: context.colors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                missionName,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: context.colors.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // View All button
                  if (user != null)
                    Container(
                      decoration: BoxDecoration(
                        color: _cardBlue.withAlpha(30),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: TextButton.icon(
                        onPressed: () =>
                            Navigator.pushNamed(context, '/departments'),
                        icon: Icon(
                          Icons.arrow_forward,
                          color: _getIconColor(_cardBlue),
                          size: 18,
                        ),
                        label: Text(
                          'View All',
                          style: TextStyle(color: context.colors.primary),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _buildDepartmentsGrid(user),
          ],
        ),
      ),
    );
  }

  Widget _buildDepartmentsGrid(UserModel? user) {
    String? missionId = user?.mission;
    // Get the mission ID from user, or use a default if not available
    String missionIdOrDefault = missionId ?? 'sabah-mission'; // Default ID

    // Get the human-readable mission name for display
    String missionName = MissionService().getMissionNameById(
      missionIdOrDefault,
    );

    // Only log when actually loading, not on every rebuild
    // print(
    //     'Loading departments for mission: $missionName (ID: $missionIdOrDefault)');

    return StreamBuilder<List<Department>>(
      stream: _getDepartmentsStream(missionIdOrDefault),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            (!snapshot.hasData || snapshot.data!.isEmpty)) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('No departments available')),
          );
        }

        final departments = snapshot.data!;

        final displayDepartments = departments.take(4).toList();
        final hasMore = departments.length > 4;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              ResponsiveCardGrid(
                minCardWidth: 190,
                maxColumns: 4,
                children: displayDepartments
                    .map(
                      (department) =>
                          _buildDepartmentCard(department, departments),
                    )
                    .toList(),
              ),
              if (hasMore) ...[
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () => Navigator.pushNamed(context, '/departments'),
                  icon: const Icon(Icons.grid_view),
                  label: Text(
                    'View All ${departments.length} Departments',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDepartmentCard(
    Department department,
    List<Department> allDepartments,
  ) {
    // Brighten the card color
    final cardColor = _brightenColor(
      department.color ?? Theme.of(context).colorScheme.surfaceContainerHighest,
    );

    return GestureDetector(
      onTap: () => _handleDepartmentTap(department, allDepartments),
      child: Container(
        decoration: _dashboardCardDecoration(
          accent: cardColor,
          icon: department.icon,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _handleDepartmentTap(department, allDepartments),
            child: Stack(
              children: [
                // Inactive badge at top-right corner
                if (!department.isActive)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.pause_circle,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Inactive',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                // Content
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Icon
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: cardColor.withAlpha(24),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          department.icon,
                          size: 24,
                          color: _getIconColor(department.color),
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Name
                      Text(
                        department.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Keep bright colors vibrant - no brightening needed for CMYK colors
  Color _brightenColor(Color color) {
    return color; // Return original bright color without modification
  }

  Color _getIconColor(Color? bgColor) {
    if (bgColor == null) return context.colors.primary;
    // Keep the department accent legible on the new translucent icon tile.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return HSLColor.fromColor(
      bgColor,
    ).withLightness(dark ? 0.75 : 0.30).toColor();
  }

  Widget _buildRecentActivitiesSection() {
    return SliverToBoxAdapter(
      child: _constrainContent(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Recent Activities',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/activities'),
                    child: const Text('View All'),
                  ),
                ],
              ),
            ),
            _buildActivitiesList(),
          ],
        ),
      ),
    );
  }

  Widget _buildActivitiesList() {
    return FutureBuilder<List<Activity>>(
      future: ActivityStorageService.instance.getActivities(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Loading activities...', style: TextStyle(fontSize: 14)),
                ],
              ),
            ),
          );
        }

        final activities = snapshot.data!.take(3).toList();

        if (activities.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 64,
                    color: Theme.of(context).dividerColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No activities yet',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: activities.map((activity) {
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: _dashboardCardDecoration(
                  accent: _cardMint,
                  icon: Icons.history_rounded,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green[50],
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.description,
                        color: Colors.green[600],
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activity.activities,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat('MMM dd, yyyy').format(activity.date),
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(
                                context,
                              ).textTheme.bodySmall?.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: Theme.of(context).dividerColor,
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  // Helper methods
  Future<void> _handleDepartmentTap(
    Department department,
    List<Department> allDepartments,
  ) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    if (!authProvider.isAuthenticated) {
      final shouldLogin = await _showLoginPrompt();
      if (shouldLogin == true && mounted) {
        final result = await Navigator.pushNamed(context, '/login');
        if (result == true && mounted) {
          _navigateToDepartment(department, allDepartments);
        }
      }
    } else {
      _navigateToDepartment(department, allDepartments);
    }
  }

  Future<bool?> _showLoginPrompt() async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Row(
          children: [
            Icon(Icons.lock_outline, color: context.colors.primary),
            const SizedBox(width: 10),
            const Text('Login Required'),
          ],
        ),
        content: const Text(
          'You need to sign in to access department forms.\n\nWould you like to login now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Login'),
          ),
        ],
      ),
    );
  }

  void _navigateToDepartment(
    Department department,
    List<Department> allDepartments,
  ) {
    Navigator.pushNamed(
      context,
      AppConstants.routeInAppWebView,
      arguments: {'url': department.formUrl, 'departmentName': department.name},
    );
  }

  Future<Map<String, int>> _getQuickStats(UserModel? user) async {
    if (user == null) return {};

    final todos = await TodoStorageService.instance.getTodos();
    final appointments = await AppointmentStorageService.instance
        .getAppointments();
    final events = await EventService.instance.getLocalEvents();
    final activities = await ActivityStorageService.instance.getActivities();

    final upcomingAppointments = appointments
        .where((a) => a.dateTime.isAfter(DateTime.now()))
        .length;
    final upcomingEvents = events
        .where((e) => e.startDate.isAfter(DateTime.now()))
        .length;

    return {
      'todos': todos.where((t) => !t.isCompleted).length,
      'appointments': upcomingAppointments + upcomingEvents,
      'activities': activities.length,
    };
  }

  Color _getRoleColor(UserModel user) {
    switch (user.userRole) {
      case UserRole.superAdmin:
        return Colors.purple;
      case UserRole.admin:
        return Colors.red;
      case UserRole.missionAdmin:
        return Colors.blue;
      case UserRole.ministerialSecretary:
        return Colors.teal;
      case UserRole.officer:
        return Colors.cyan;
      case UserRole.director:
        return Colors.deepPurple;
      case UserRole.editor:
        return Colors.orange;
      case UserRole.churchTreasurer:
        return Colors.amber.shade800;
      case UserRole.districtPastor:
        return Colors.indigo;
      case UserRole.user:
        return Colors.green;
    }
  }

  IconData _getRoleIcon(UserModel user) {
    switch (user.userRole) {
      case UserRole.superAdmin:
        return Icons.verified_user;
      case UserRole.admin:
        return Icons.admin_panel_settings;
      case UserRole.missionAdmin:
        return Icons.business;
      case UserRole.ministerialSecretary:
        return Icons.book;
      case UserRole.officer:
        return Icons.badge;
      case UserRole.director:
        return Icons.supervisor_account;
      case UserRole.editor:
        return Icons.edit;
      case UserRole.churchTreasurer:
        return Icons.account_balance_wallet;
      case UserRole.districtPastor:
        return Icons.location_city;
      case UserRole.user:
        return Icons.person;
    }
  }

  // Quick Add Activity Bottom Sheet
  // Unused method - kept for reference
  // ignore: unused_element
  void _showQuickAddActivityBottomSheet() {
    final activityController = TextEditingController();
    final mileageController = TextEditingController(text: '0');
    final noteController = TextEditingController();
    final locationController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    String selectedActivityType = 'Other';

    final activityTypes = [
      'Visitation',
      'Bible Study',
      'Prayer Meeting',
      'Wedding',
      'Funeral',
      'Counseling',
      'Other',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 20,
              right: 20,
              top: 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.event_note,
                        color: context.colors.primary,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Quick Add Activity',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null) {
                        setState(() => selectedDate = picked);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: context.colors.outline),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today,
                            size: 18,
                            color: context.colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Date: ${DateFormat('MMM dd, yyyy').format(selectedDate)}',
                            style: const TextStyle(fontSize: 16),
                          ),
                          const Spacer(),
                          const Icon(Icons.arrow_drop_down),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      border: Border.all(color: context.colors.outline),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(4),
                        topRight: Radius.circular(4),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: selectedActivityType,
                        onChanged: (String? newValue) {
                          if (newValue != null) {
                            setState(() {
                              selectedActivityType = newValue;
                              if (newValue != 'Other') {
                                activityController.text =
                                    {
                                      'Visitation': 'Visitation to ',
                                      'Bible Study': 'Bible Study on ',
                                      'Prayer Meeting': 'Prayer Meeting with ',
                                      'Wedding': 'Wedding of ',
                                      'Funeral': 'Funeral service for ',
                                      'Counseling': 'Counseling session with ',
                                    }[newValue] ??
                                    '';
                                activityController.selection =
                                    TextSelection.fromPosition(
                                      TextPosition(
                                        offset: activityController.text.length,
                                      ),
                                    );
                              }
                            });
                          }
                        },
                        items: activityTypes.map<DropdownMenuItem<String>>((
                          String type,
                        ) {
                          return DropdownMenuItem<String>(
                            value: type,
                            child: Row(
                              children: [
                                _getActivityTypeIcon(type),
                                const SizedBox(width: 12),
                                Text(type),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: context.colors.outline),
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(4),
                        bottomRight: Radius.circular(4),
                      ),
                    ),
                    child: TextField(
                      controller: activityController,
                      decoration: InputDecoration(
                        hintText: selectedActivityType == 'Other'
                            ? 'Enter your activity'
                            : 'Details about ${selectedActivityType.toLowerCase()}',
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(12),
                      ),
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: mileageController,
                    decoration: const InputDecoration(
                      labelText: 'Mileage',
                      hintText: 'Enter distance in km',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+\.?\d{0,2}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: locationController,
                          decoration: const InputDecoration(
                            labelText: 'Location (Optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: noteController,
                          decoration: const InputDecoration(
                            labelText: 'Notes (Optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.colors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: () async {
                      if (activityController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter activity details'),
                          ),
                        );
                        return;
                      }

                      try {
                        final mileage =
                            double.tryParse(mileageController.text) ?? 0.0;
                        final formattedActivity =
                            selectedActivityType == 'Other'
                            ? activityController.text.trim()
                            : '[$selectedActivityType] ${activityController.text.trim()}';

                        final submitter = context.read<AuthProvider>().user;
                        final activity = Activity(
                          id: const Uuid().v4(),
                          date: selectedDate,
                          activities: formattedActivity,
                          mileage: mileage,
                          note: noteController.text.trim(),
                          location: locationController.text.trim().isEmpty
                              ? null
                              : locationController.text.trim(),
                          createdAt: DateTime.now(),
                          userName: submitter?.displayName,
                          missionId: submitter?.mission,
                          districtId: submitter?.district,
                        );

                        final success = await ActivityStorageService.instance
                            .addActivity(activity);

                        if (success && context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '$selectedActivityType activity added successfully',
                              ),
                              behavior: SnackBarBehavior.floating,
                              action: SnackBarAction(
                                label: 'View All',
                                onPressed: () =>
                                    Navigator.pushNamed(context, '/activities'),
                              ),
                            ),
                          );
                          if (mounted) setState(() {});
                        }
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error: ${e.toString()}')),
                        );
                      }
                    },
                    child: const Text('SAVE ACTIVITY'),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Quick Add Todo Bottom Sheet
  // Unused method - kept for reference
  // ignore: unused_element
  void _showQuickAddTodoBottomSheet() {
    final todoController = TextEditingController();
    int selectedPriority = 1; // 0: Low, 1: Medium, 2: High

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 20,
              right: 20,
              top: 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.add_task,
                      color: context.colors.primary,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Quick Add Todo',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(),
                const SizedBox(height: 8),
                TextField(
                  controller: todoController,
                  decoration: const InputDecoration(
                    labelText: 'Todo',
                    hintText: 'Enter your todo item',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Priority:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildPriorityChip(
                        'Low',
                        0,
                        selectedPriority,
                        Colors.green,
                        (priority) {
                          setState(() => selectedPriority = priority);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildPriorityChip(
                        'Medium',
                        1,
                        selectedPriority,
                        Colors.orange,
                        (priority) {
                          setState(() => selectedPriority = priority);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildPriorityChip(
                        'High',
                        2,
                        selectedPriority,
                        Colors.red,
                        (priority) {
                          setState(() => selectedPriority = priority);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: () async {
                    if (todoController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter todo details'),
                        ),
                      );
                      return;
                    }

                    try {
                      await TodoStorageService.instance.createTodo(
                        content: todoController.text.trim(),
                        priority: selectedPriority,
                      );

                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text('Todo added successfully'),
                            behavior: SnackBarBehavior.floating,
                            action: SnackBarAction(
                              label: 'View All',
                              onPressed: () =>
                                  Navigator.pushNamed(context, '/todos'),
                            ),
                          ),
                        );
                        if (mounted) setState(() {});
                      }
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: ${e.toString()}')),
                      );
                    }
                  },
                  child: const Text('ADD TODO'),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPriorityChip(
    String label,
    int priority,
    int selectedPriority,
    Color color,
    Function(int) onSelect,
  ) {
    final isSelected = priority == selectedPriority;
    return InkWell(
      onTap: () => onSelect(priority),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? color : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isSelected ? Colors.white : color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // Inline priority chip for todo section
  Widget _buildInlinePriorityChip(String label, int priority, Color color) {
    final isSelected = priority == _selectedTodoPriority;
    return InkWell(
      onTap: () {
        setState(() {
          _selectedTodoPriority = priority;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color, width: isSelected ? 2 : 1),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isSelected ? Colors.white : color,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // Save activity inline
  Future<void> _saveActivityInline() async {
    if (_activityController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter activity details')),
      );
      return;
    }

    try {
      final mileage = double.tryParse(_mileageController.text) ?? 0.0;
      final formattedActivity = _selectedActivityType == 'Other'
          ? _activityController.text.trim()
          : '[$_selectedActivityType] ${_activityController.text.trim()}';

      final submitter = context.read<AuthProvider>().user;
      final activity = Activity(
        id: const Uuid().v4(),
        date: _selectedActivityDate,
        activities: formattedActivity,
        mileage: mileage,
        note: _noteController.text.trim(),
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        createdAt: DateTime.now(),
        userName: submitter?.displayName,
        missionId: submitter?.mission,
        districtId: submitter?.district,
      );

      final success = await ActivityStorageService.instance.addActivity(
        activity,
      );

      if (success && mounted) {
        // Clear the inputs
        _activityController.clear();
        _mileageController.text = '0';
        _locationController.clear();
        _noteController.clear();
        // Reset to today and Other
        setState(() {
          _selectedActivityDate = DateTime.now();
          _selectedActivityType = 'Other';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$_selectedActivityType activity added successfully'),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'View All',
              onPressed: () => Navigator.pushNamed(context, '/activities'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
      }
    }
  }

  // Save todo inline
  Future<void> _saveTodoInline() async {
    if (_todoController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter todo details')),
      );
      return;
    }

    try {
      await TodoStorageService.instance.createTodo(
        content: _todoController.text.trim(),
        priority: _selectedTodoPriority,
      );

      if (mounted) {
        // Clear the input
        _todoController.clear();
        // Reset priority to Medium
        setState(() {
          _selectedTodoPriority = 1;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Todo added successfully'),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'View All',
              onPressed: () => Navigator.pushNamed(context, '/todos'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
      }
    }
  }

  Widget _getActivityTypeIcon(String activityType) {
    IconData iconData;
    Color iconColor;

    switch (activityType) {
      case 'Visitation':
        iconData = Icons.home;
        iconColor = Colors.green;
        break;
      case 'Bible Study':
        iconData = Icons.book;
        iconColor = Colors.blue;
        break;
      case 'Prayer Meeting':
        iconData = Icons.people;
        iconColor = Colors.indigo;
        break;
      case 'Wedding':
        iconData = Icons.favorite;
        iconColor = Colors.pink;
        break;
      case 'Funeral':
        iconData = Icons.assistant;
        iconColor = Colors.grey;
        break;
      case 'Counseling':
        iconData = Icons.psychology;
        iconColor = Colors.purple;
        break;
      case 'Other':
      default:
        iconData = Icons.add_circle_outline;
        iconColor = Colors.orange;
        break;
    }

    return Icon(iconData, color: iconColor, size: 20);
  }
}
