import 'package:flutter/material.dart';
import 'package:pastor_report/services/user_management_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/region_service.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/models/district_model.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final userService = UserManagementService();
  String _searchQuery = '';
  String? _selectedMissionFilter;
  UserModel? _currentUser;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    try {
      _currentUser = await userService.getCurrentUser();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Error loading current user: $e');
    }
  }

  List<UserModel> _applyFilters(List<UserModel> users) {
    var filtered = users;

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((user) {
        return user.displayName.toLowerCase().contains(
              _searchQuery.toLowerCase(),
            ) ||
            user.email.toLowerCase().contains(_searchQuery.toLowerCase());
      }).toList();
    }

    // Apply mission filter (compare both ID and name since users might have either)
    if (_selectedMissionFilter != null && _selectedMissionFilter!.isNotEmpty) {
      filtered = filtered.where((user) {
        if (user.mission == null) return false;
        // Check if mission matches directly OR if the mission name matches
        return user.mission == _selectedMissionFilter ||
            MissionService().getMissionNameById(user.mission) ==
                MissionService().getMissionNameById(_selectedMissionFilter);
      }).toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return NavigationPageSurface(
      pattern: LineBackgroundPattern.admin,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          child: RefreshIndicator(
            onRefresh: () async {
              setState(() {});
            },
            child: CustomScrollView(
              slivers: [
                NavigationPageHeader(
                  title: 'User Management',
                  subtitle: 'Manage accounts, roles, and mission assignments.',
                  icon: Icons.people_alt_rounded,
                  onBack: () => Navigator.pop(context),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: navigationCardDecoration(context),
                      child: Column(
                        children: [
                          _buildSearchBar(),
                          const SizedBox(height: 12),
                          _buildFilterRow(),
                        ],
                      ),
                    ),
                  ),
                ),
                _buildUserList(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return TextField(
      decoration: InputDecoration(
        hintText: 'Search users by name or email...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  setState(() {
                    _searchQuery = '';
                  });
                },
              )
            : null,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface.withAlpha(140),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (value) {
        setState(() {
          _searchQuery = value;
        });
      },
    );
  }

  Widget _buildFilterRow() {
    return StreamBuilder<List<UserModel>>(
      stream: userService.getUsersStream(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();

        final allUsers = snapshot.data!;
        // Get unique mission IDs and normalize them
        final missionIds = allUsers
            .map((u) => u.mission)
            .where((m) => m != null && m.isNotEmpty)
            .toSet()
            .toList();

        // Sort missions by name
        final missions = missionIds
          ..sort((a, b) {
            final nameA = MissionService().getMissionNameById(a);
            final nameB = MissionService().getMissionNameById(b);
            return nameA.compareTo(nameB);
          });

        return DropdownButtonFormField<String>(
          initialValue: _selectedMissionFilter,
          decoration: InputDecoration(
            labelText: 'Filter by Mission',
            prefixIcon: const Icon(Icons.business, size: 20),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface.withAlpha(140),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            isDense: true,
          ),
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: null, child: Text('All Missions')),
            ...missions.map(
              (m) => DropdownMenuItem(
                value: m,
                child: Text(
                  MissionService().getMissionNameById(m),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          onChanged: (value) {
            setState(() {
              _selectedMissionFilter = value;
            });
          },
        );
      },
    );
  }

  Widget _buildUserList() {
    return StreamBuilder<List<UserModel>>(
      stream: userService.getUsersStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverFillRemaining(
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text('Error: ${snapshot.error}'),
                ],
              ),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No users found',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }

        final allUsers = snapshot.data!;
        final filteredUsers = _applyFilters(allUsers);

        if (filteredUsers.isEmpty) {
          return const SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_off, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No users match your search',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }

        // Group users by role
        Map<UserRole, List<UserModel>> usersByRole = {};
        for (var user in filteredUsers) {
          if (!usersByRole.containsKey(user.userRole)) {
            usersByRole[user.userRole] = [];
          }
          usersByRole[user.userRole]!.add(user);
        }

        // Sort roles by level in descending order (highest level first)
        final sortedRoles = usersByRole.keys.toList()
          ..sort((a, b) => b.level.compareTo(a.level));

        // Create a list of widgets for each role group
        List<Widget> roleGroups = [];
        for (var role in sortedRoles) {
          roleGroups.add(_buildRoleSectionHeader(role));
          roleGroups.addAll(
            usersByRole[role]!.map((user) => _buildUserCard(user)).toList(),
          );
          roleGroups.add(
            const SizedBox(height: 24),
          ); // Add space between role groups
        }

        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => roleGroups[index],
              childCount: roleGroups.length,
            ),
          ),
        );
      },
    );
  }

  Widget _buildRoleSectionHeader(UserRole role) {
    Color roleColor = _getRoleColor(role, Theme.of(context).brightness);
    IconData roleIcon = _getRoleIcon(role);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
      child: Row(
        children: [
          Icon(roleIcon, color: roleColor, size: 24),
          const SizedBox(width: 12),
          Text(
            '${role.displayName}s', // Pluralize the role name
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: roleColor.withOpacity(
                  Theme.of(context).brightness == Brightness.dark ? 0.3 : 0.2,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _getRoleDescription(role),
                style: TextStyle(
                  fontSize: 12,
                  color: roleColor,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserCard(UserModel user) {
    // Get role color for the card
    final brightness = Theme.of(context).brightness;
    final roleColor = _getRoleColor(user.userRole, brightness);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: navigationCardDecoration(context, accent: roleColor),
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            // Role indicator in top right corner
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: roleColor,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Center(
                  child: Icon(
                    _getRoleIcon(user.userRole),
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _showUserDetails(user),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // Avatar
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            roleColor.withOpacity(
                              Theme.of(context).brightness == Brightness.dark
                                  ? 0.6
                                  : 0.8,
                            ),
                            roleColor,
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _getRoleIcon(user.userRole),
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    // User info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.displayName,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            user.email,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildChip(
                                user.role ?? 'User',
                                _getRoleIcon(user.userRole),
                                _getRoleColor(
                                  user.userRole,
                                  brightness,
                                ).withOpacity(
                                  Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? 0.2
                                      : 0.1,
                                ),
                                _getRoleColor(user.userRole, brightness),
                              ),
                              if (user.mission != null)
                                _buildChip(
                                  MissionService().getMissionNameById(
                                    user.mission,
                                  ),
                                  Icons.business,
                                  Colors.blue.shade100,
                                  Colors.blue.shade700,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Action buttons
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Role management button
                        IconButton(
                          icon: Icon(
                            Icons.manage_accounts,
                            color:
                                _currentUser?.userRole.canManageRole(
                                      user.userRole,
                                    ) ==
                                    true
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                          ),
                          onPressed:
                              _currentUser?.userRole.canManageRole(
                                    user.userRole,
                                  ) ==
                                  true
                              ? () => _showChangeRoleDialog(user)
                              : null,
                          tooltip: 'Manage Role',
                        ),
                        // Change mission button — global admin/super admin
                        // only; the rules only let a mission admin claim an
                        // unclaimed sign-in into their own mission, not
                        // reassign an already-approved user's mission.
                        if (_currentUser?.isAdmin == true)
                          IconButton(
                            icon: Icon(
                              Icons.business,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            onPressed: () => _showChangeMissionDialog(user),
                            tooltip: 'Change Mission',
                          ),
                        // Delete button
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline,
                            color:
                                _currentUser?.userRole.canManageRole(
                                      user.userRole,
                                    ) ==
                                    true
                                ? Colors.red.shade400
                                : Colors.grey,
                          ),
                          onPressed:
                              _currentUser?.userRole.canManageRole(
                                    user.userRole,
                                  ) ==
                                  true
                              ? () => _confirmDeleteUser(user)
                              : null,
                          tooltip: 'Delete User',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper method to get role icon
  IconData _getRoleIcon(UserRole role) {
    switch (role) {
      case UserRole.superAdmin:
        return Icons.security;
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
        return Icons.edit_note;
      case UserRole.churchTreasurer:
        return Icons.account_balance_wallet;
      case UserRole.districtPastor:
        return Icons.location_city;
      case UserRole.user:
        return Icons.person;
    }
  }

  // Helper method to get role color based on theme
  Color _getRoleColor(UserRole role, Brightness brightness) {
    switch (role) {
      case UserRole.superAdmin:
        return brightness == Brightness.dark
            ? Colors.deepPurple.shade200
            : Colors.deepPurple.shade700;
      case UserRole.admin:
        return brightness == Brightness.dark
            ? Colors.red.shade200
            : Colors.red.shade700;
      case UserRole.missionAdmin:
        return brightness == Brightness.dark
            ? Colors.blue.shade200
            : Colors.blue.shade700;
      case UserRole.ministerialSecretary:
        return brightness == Brightness.dark
            ? Colors.teal.shade200
            : Colors.teal.shade700;
      case UserRole.officer:
        return brightness == Brightness.dark
            ? Colors.cyan.shade200
            : Colors.cyan.shade700;
      case UserRole.director:
        return brightness == Brightness.dark
            ? Colors.purple.shade200
            : Colors.deepPurple.shade700;
      case UserRole.editor:
        return brightness == Brightness.dark
            ? Colors.green.shade200
            : Colors.green.shade700;
      case UserRole.churchTreasurer:
        return brightness == Brightness.dark
            ? Colors.amber.shade200
            : Colors.amber.shade800;
      case UserRole.districtPastor:
        return brightness == Brightness.dark
            ? Colors.indigo.shade200
            : Colors.indigo.shade700;
      case UserRole.user:
        return brightness == Brightness.dark
            ? AppColors.primaryLight
            : AppColors.primaryDark;
    }
  }

  // Legacy method for compatibility
  Color _getRoleColorLegacy(UserRole role) {
    switch (role) {
      case UserRole.superAdmin:
        return Colors.deepPurple;
      case UserRole.admin:
        return Colors.red.shade700;
      case UserRole.missionAdmin:
        return Colors.blue.shade700;
      case UserRole.ministerialSecretary:
        return Colors.teal.shade700;
      case UserRole.officer:
        return Colors.cyan.shade700;
      case UserRole.director:
        return Colors.deepPurple.shade700;
      case UserRole.editor:
        return Colors.green.shade700;
      case UserRole.churchTreasurer:
        return Colors.amber.shade800;
      case UserRole.districtPastor:
        return Colors.indigo.shade700;
      case UserRole.user:
        return AppColors.primaryDark;
    }
  }

  Widget _buildChip(
    String label,
    IconData icon,
    Color bgColor,
    Color textColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: textColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showUserDetails(UserModel user) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header + details scroll together, so long content (or a
            // larger text scale) never overflows a fixed-height sheet —
            // just scrolls within the max-height cap above instead.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: user.isAdmin
                              ? [Colors.red, Colors.red.shade700]
                              : [
                                  Theme.of(context).colorScheme.primary,
                                  Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                                ],
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              user.isAdmin
                                  ? Icons.admin_panel_settings
                                  : Icons.person,
                              size: 40,
                              color: user.isAdmin
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            user.displayName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              user.isAdmin ? 'Admin' : 'Pastor',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildDetailRow(Icons.email, 'Email', user.email),
                          const SizedBox(height: 16),
                          _buildDetailRow(Icons.badge, 'User ID', user.uid),
                          if (user.mission != null &&
                              user.mission!.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            FutureBuilder<Mission?>(
                              future: MissionService.instance.getMissionByID(
                                user.mission!,
                              ),
                              builder: (context, snapshot) {
                                final missionName =
                                    snapshot.data?.name ?? user.mission!;
                                return _buildDetailRow(
                                  Icons.business,
                                  'Mission',
                                  missionName,
                                );
                              },
                            ),
                          ],
                          if (user.district != null) ...[
                            const SizedBox(height: 16),
                            FutureBuilder<String>(
                              future: DistrictService().getDistrictNameById(
                                user.district,
                              ),
                              builder: (context, snapshot) {
                                final districtName =
                                    snapshot.data ?? user.district!;
                                return _buildDetailRow(
                                  Icons.map,
                                  'District',
                                  districtName,
                                );
                              },
                            ),
                          ],
                          if (user.region != null) ...[
                            const SizedBox(height: 16),
                            FutureBuilder<String>(
                              future: RegionService().getRegionNameById(
                                user.region,
                              ),
                              builder: (context, snapshot) {
                                final regionName =
                                    snapshot.data ?? user.region!;
                                return _buildDetailRow(
                                  Icons.place,
                                  'Region',
                                  regionName,
                                );
                              },
                            ),
                          ],
                          if (user.role != null) ...[
                            const SizedBox(height: 16),
                            _buildDetailRow(Icons.work, 'Position', user.role!),
                          ],
                          const SizedBox(height: 24),
                          // Actions
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed:
                                  _currentUser?.userRole.canManageRole(
                                        user.userRole,
                                      ) ==
                                      true
                                  ? () {
                                      Navigator.pop(context);
                                      _showChangeRoleDialog(user);
                                    }
                                  : null,
                              icon: const Icon(Icons.manage_accounts),
                              label: const Text('Manage User Role'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: user.isAdmin
                                    ? Colors.red
                                    : Theme.of(context).colorScheme.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.all(16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          if (_currentUser?.isAdmin == true) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.pop(context);
                                  _showChangeMissionDialog(user);
                                },
                                icon: const Icon(Icons.business),
                                label: const Text('Change Mission'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(
                                    context,
                                  ).colorScheme.primary,
                                  padding: const EdgeInsets.all(16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          SizedBox(
                            height: MediaQuery.of(context).padding.bottom,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Show a dialog to change user role
  Future<void> _showChangeRoleDialog(UserModel user) async {
    if (_currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to determine your permissions')),
      );
      return;
    }

    // Only show roles that the current user can assign
    List<UserRole> availableRoles = [];

    for (var role in UserRole.values) {
      if (_currentUser!.userRole.canManageRole(role)) {
        availableRoles.add(role);
      }
    }

    if (availableRoles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You don\'t have permission to change roles'),
        ),
      );
      return;
    }

    UserRole selectedRole = user.userRole;

    final newRole = await showModalBottomSheet<UserRole>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Header
            Row(
              children: [
                Icon(
                  Icons.manage_accounts,
                  color: Theme.of(context).colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Text(
                  'Change Role',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),

            const Divider(height: 24),

            Text(
              'Select a new role for ${user.displayName}',
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            // Role selection list — scrolls on its own so a long role list
            // (e.g. every role, for a super admin) can never overflow the
            // sheet's max height above, regardless of device/text scale.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: availableRoles
                      .map(
                        (role) => _buildRoleSelectionTile(
                          role: role,
                          isSelected: selectedRole == role,
                          onTap: () {
                            selectedRole = role;
                            Navigator.pop(context, role);
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Cancel button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            // Add padding for bottom safe area
            SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );

    if (newRole != null && newRole != user.userRole) {
      try {
        await userService.updateUserRole(uid: user.uid, newRole: newRole);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 12),
                Text(
                  'Role updated for ${user.displayName} to ${newRole.displayName}',
                ),
              ],
            ),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(child: Text('Error: $e')),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  Future<void> _showChangeMissionDialog(UserModel user) async {
    final assignment = await showModalBottomSheet<_MissionAssignment>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ChangeMissionSheet(
        targetUser: user,
        currentMissionId: user.mission,
        currentDistrictId: user.district,
      ),
    );
    if (assignment == null) return;

    try {
      await userService.updateUserProfile(
        uid: user.uid,
        mission: assignment.missionId,
        district: assignment.districtId,
        region: assignment.regionId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Mission updated for ${user.displayName}'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  // Confirm and delete user
  Future<void> _confirmDeleteUser(UserModel user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Colors.red.shade400,
              size: 28,
            ),
            const SizedBox(width: 12),
            const Text('Delete User'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to delete this user?'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey.shade800
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.displayName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    user.email,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    user.role ?? 'User',
                    style: TextStyle(
                      color: _getRoleColor(
                        user.userRole,
                        Theme.of(context).brightness,
                      ),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'This action cannot be undone. The user and all their Borang B reports will be permanently removed from the system.',
              style: TextStyle(color: Colors.red.shade700, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await userService.deleteUser(user.uid);
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${user.displayName} has been deleted from user database',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '✅ User document deleted\n✅ All Borang B reports deleted',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 4),
                const Text(
                  '⚠️ Firebase Auth account remains - delete manually from Firebase Console > Authentication',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );

        // Refresh the user list
        setState(() {});
      } catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(child: Text('Error deleting user: $e')),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  // Helper method to build role selection tile for the bottom sheet
  Widget _buildRoleSelectionTile({
    required UserRole role,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final brightness = Theme.of(context).brightness;
    final roleColor = _getRoleColor(role, brightness);
    final roleIcon = _getRoleIcon(role);
    final roleDescription = _getRoleDescription(role);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? roleColor.withOpacity(
                  Theme.of(context).brightness == Brightness.dark ? 0.2 : 0.1,
                )
              : (brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.surfaceContainerHighest
                    : Colors.grey.shade50),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? roleColor
                : (brightness == Brightness.dark
                      ? Theme.of(context).colorScheme.outline
                      : Colors.grey.shade200),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: roleColor.withOpacity(
                  Theme.of(context).brightness == Brightness.dark ? 0.2 : 0.1,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(roleIcon, color: roleColor, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    role.displayName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    roleDescription,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: roleColor, size: 24),
          ],
        ),
      ),
    );
  }

  // Helper method for role description
  String _getRoleDescription(UserRole role) {
    switch (role) {
      case UserRole.superAdmin:
        return 'Full system access';
      case UserRole.admin:
        return 'Manage users and missions';
      case UserRole.missionAdmin:
        return 'Manage own mission';
      case UserRole.ministerialSecretary:
        return 'View and manage Borang B reports';
      case UserRole.officer:
        return 'Mission-level officer access';
      case UserRole.director:
        return 'Mission-level director access';
      case UserRole.editor:
        return 'Edit department URLs';
      case UserRole.churchTreasurer:
        return 'Manage financial reports';
      case UserRole.districtPastor:
        return 'Manage churches and reports in own district';
      case UserRole.user:
        return 'Basic access';
    }
  }
}

class _MissionAssignment {
  final String missionId;
  final String? districtId;
  final String? regionId;

  _MissionAssignment({required this.missionId, this.districtId, this.regionId});
}

/// Bottom sheet to reassign an already-approved user's mission (and
/// optionally district). Global-admin only: see the gate on the button
/// that opens this in the card above.
class _ChangeMissionSheet extends StatefulWidget {
  final UserModel targetUser;
  final String? currentMissionId;
  final String? currentDistrictId;

  const _ChangeMissionSheet({
    required this.targetUser,
    this.currentMissionId,
    this.currentDistrictId,
  });

  @override
  State<_ChangeMissionSheet> createState() => _ChangeMissionSheetState();
}

class _ChangeMissionSheetState extends State<_ChangeMissionSheet> {
  final MissionService _missionService = MissionService();
  final DistrictService _districtService = DistrictService.instance;

  List<Mission> _missions = [];
  List<District> _districts = [];
  String? _selectedMissionId;
  String? _selectedDistrictId;
  bool _loadingMissions = true;
  bool _loadingDistricts = false;

  @override
  void initState() {
    super.initState();
    _selectedMissionId = widget.currentMissionId;
    _loadMissions();
  }

  Future<void> _loadMissions() async {
    try {
      final missions = await _missionService.getAllMissions();
      if (!mounted) return;
      setState(() {
        _missions = missions;
        _loadingMissions = false;
      });
      if (_selectedMissionId != null && _selectedMissionId!.isNotEmpty) {
        await _loadDistricts(
          _selectedMissionId!,
          preselectDistrictId: widget.currentDistrictId,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMissions = false);
    }
  }

  Future<void> _loadDistricts(
    String missionId, {
    String? preselectDistrictId,
  }) async {
    setState(() {
      _loadingDistricts = true;
      _districts = [];
      _selectedDistrictId = null;
    });
    try {
      final districts = await _districtService.getDistrictsByMission(missionId);
      if (!mounted) return;
      setState(() {
        _districts = districts;
        _loadingDistricts = false;
        if (preselectDistrictId != null &&
            districts.any((d) => d.id == preselectDistrictId)) {
          _selectedDistrictId = preselectDistrictId;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingDistricts = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              width: 40,
              height: 4,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              children: [
                Icon(
                  Icons.business,
                  color: Theme.of(context).colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Change Mission',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Text(
              'Reassign ${widget.targetUser.displayName} to a different '
              'mission (and optionally district).',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            _loadingMissions
                ? const Center(child: CircularProgressIndicator())
                : DropdownButtonFormField<String>(
                    initialValue: _selectedMissionId,
                    decoration: const InputDecoration(
                      labelText: 'Mission',
                      border: OutlineInputBorder(),
                    ),
                    items: _missions
                        .map(
                          (m) => DropdownMenuItem(
                            value: m.id,
                            child: Text(m.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      setState(() => _selectedMissionId = value);
                      if (value != null) _loadDistricts(value);
                    },
                  ),
            const SizedBox(height: 16),
            if (_selectedMissionId != null)
              _loadingDistricts
                  ? const Center(child: CircularProgressIndicator())
                  : DropdownButtonFormField<String>(
                      initialValue: _selectedDistrictId,
                      decoration: const InputDecoration(
                        labelText: 'District (optional)',
                        border: OutlineInputBorder(),
                      ),
                      items: _districts
                          .map(
                            (d) => DropdownMenuItem(
                              value: d.id,
                              child: Text(d.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _selectedDistrictId = value),
                    ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _selectedMissionId == null
                        ? null
                        : () {
                            String? regionId;
                            if (_selectedDistrictId != null) {
                              for (final d in _districts) {
                                if (d.id == _selectedDistrictId) {
                                  regionId = d.regionId;
                                  break;
                                }
                              }
                            }
                            Navigator.pop(
                              context,
                              _MissionAssignment(
                                missionId: _selectedMissionId!,
                                districtId: _selectedDistrictId,
                                regionId: regionId,
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );
  }
}
