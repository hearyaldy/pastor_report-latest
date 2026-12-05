import 'package:pastor_report/widgets/profile_design.dart';
import 'package:pastor_report/widgets/logout_confirmation_sheet.dart';
import 'package:pastor_report/widgets/account_avatar.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/theme_provider.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/services/user_management_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/region_service.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/profile_picture_service.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final UserManagementService _userService = UserManagementService();
  final _displayNameController = TextEditingController();
  bool _isEditing = false;
  bool _isLoading = false;
  String? _profilePicturePath;

  // Maps to store mission, region and district names by ID
  Map<String, String> _missionNames = {};
  Map<String, String> _regionNames = {};
  Map<String, String> _districtNames = {};

  @override
  void initState() {
    super.initState();
    _loadMissionsAndNames();
    _loadProfilePicture();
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
    _displayNameController.dispose();
    super.dispose();
  }

  // Load region and district names — mission/district/region/role are now
  // admin-assigned (at approval or via User Management), not self-editable,
  // so this just feeds the read-only display below.
  Future<void> _loadMissionsAndNames() async {
    try {
      final allMissions = await MissionService.instance.getAllMissions();
      if (!mounted) return;
      setState(() {
        _missionNames = {for (var m in allMissions) m.id: m.name};
      });

      final allRegions = await RegionService.instance.getAllRegions();
      if (!mounted) return;
      setState(() {
        _regionNames = {for (var r in allRegions) r.id: r.name};
      });

      final allDistricts = await DistrictService.instance.getAllDistricts();
      if (!mounted) return;
      setState(() {
        _districtNames = {for (var d in allDistricts) d.id: d.name};
      });
    } catch (e) {
      debugPrint('Error loading profile assignments: $e');
    }
  }

  // Get mission name from ID — getMissionNameById() falls back to the raw
  // ID when a mission isn't in its hardcoded list/cache yet, which showed
  // up for admin-assigned missions that aren't in that static list.
  String _getMissionName(String? missionId) {
    if (missionId == null || missionId.isEmpty) return 'Not assigned';
    return _missionNames[missionId] ?? missionId;
  }

  // Get region name from ID
  String _getRegionName(String? regionId) {
    if (regionId == null || regionId.isEmpty) return 'Not assigned';
    return _regionNames[regionId] ?? regionId;
  }

  // Get district name from ID
  String _getDistrictName(String? districtId) {
    if (districtId == null || districtId.isEmpty) return 'Not assigned';
    return _districtNames[districtId] ?? districtId;
  }

  Future<void> _saveProfile() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    setState(() => _isLoading = true);

    try {
      await _userService.updateUserProfile(
        uid: authProvider.user!.uid,
        displayName: _displayNameController.text.trim(),
      );

      if (!mounted) return;

      // Refresh auth provider
      await authProvider.refreshUser();

      setState(() {
        _isEditing = false;
        _isLoading = false;
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      setState(() => _isLoading = false);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update profile: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _changePassword() async {
    final TextEditingController currentPasswordController =
        TextEditingController();
    final TextEditingController newPasswordController = TextEditingController();
    final TextEditingController confirmPasswordController =
        TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current Password',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: newPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Password',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                  helperText: 'At least 6 characters',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: confirmPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm New Password',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (newPasswordController.text !=
                  confirmPasswordController.text) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Passwords do not match')),
                );
                return;
              }

              if (newPasswordController.text.length < 6) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Password must be at least 6 characters'),
                  ),
                );
                return;
              }

              Navigator.pop(context, true);
            },
            child: const Text('Change Password'),
          ),
        ],
      ),
    );

    if (result == true && mounted) {
      try {
        await _userService.updatePassword(newPasswordController.text);

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password changed successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _resetPassword() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final email = authProvider.user?.email;

    if (email == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Password'),
        content: Text(
          'A password reset link will be sent to:\n\n$email\n\nAre you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _userService.sendPasswordResetEmail(email);

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset link sent to your email!'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send reset link: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await showLogoutConfirmationSheet(context);

    if (confirmed == true && context.mounted) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await authProvider.signOut();

      if (context.mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppConstants.routeWelcome,
          (route) => false,
        );
      }
    }
  }

  // Show profile picture options
  Future<void> _showProfilePictureOptions() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Profile Picture',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: AppTheme.primary),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: AppTheme.primary),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            if (_profilePicturePath != null)
              ListTile(
                leading: const Icon(Icons.delete, color: AppTheme.error),
                title: const Text('Remove Photo'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );

    if (result != null && mounted) {
      if (result == 'camera') {
        await _takePhoto();
      } else if (result == 'gallery') {
        await _pickFromGallery();
      } else if (result == 'remove') {
        await _removeProfilePicture();
      }
    }
  }

  // Take photo with camera
  Future<void> _takePhoto() async {
    try {
      final path = await ProfilePictureService.instance.takeProfilePicture();
      if (path != null && mounted) {
        setState(() {
          _profilePicturePath = path;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile picture updated!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to take photo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Pick from gallery
  Future<void> _pickFromGallery() async {
    try {
      final path = await ProfilePictureService.instance.pickProfilePicture();
      if (path != null && mounted) {
        setState(() {
          _profilePicturePath = path;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile picture updated!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Remove profile picture
  Future<void> _removeProfilePicture() async {
    try {
      await ProfilePictureService.instance.clearProfilePicture();
      if (mounted) {
        setState(() {
          _profilePicturePath = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile picture removed'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove photo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NavigationPageSurface(
      pattern: LineBackgroundPattern.profile,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          maxWidth: 1080,
          child: CustomScrollView(
            slivers: [
              NavigationPageHeader(
                title: 'Profile',
                subtitle: 'Your account, ministry assignment, and preferences.',
                icon: Icons.account_circle_outlined,
                actions: [
                  IconButton(
                    tooltip: 'Settings',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => Navigator.pushNamed(
                      context,
                      AppConstants.routeSettings,
                    ),
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Consumer<AuthProvider>(
                  builder: (context, authProvider, _) {
                    final user = authProvider.user;
                    if (user == null) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.account_circle_outlined,
                                size: 64,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(height: 20),
                              Text(
                                'Your account awaits',
                                style: theme.textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Sign in to manage your profile and preferences.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 24),
                              FilledButton(
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppConstants.routeWelcome,
                                ),
                                child: const Text('Sign in'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final assignments = <Widget>[
                      if (user.mission?.isNotEmpty ?? false)
                        ProfileDetail(
                          label: 'Mission',
                          value: _getMissionName(user.mission),
                          icon: Icons.church_outlined,
                        ),
                      if (user.region?.isNotEmpty ?? false)
                        ProfileDetail(
                          label: 'Region',
                          value: _getRegionName(user.region),
                          icon: Icons.map_outlined,
                        ),
                      if (user.district?.isNotEmpty ?? false)
                        ProfileDetail(
                          label: 'District',
                          value: _getDistrictName(user.district),
                          icon: Icons.location_city_outlined,
                        ),
                      if (user.role?.isNotEmpty ?? false)
                        ProfileDetail(
                          label: 'Role',
                          value: user.role!,
                          icon: Icons.badge_outlined,
                        ),
                    ];
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        0,
                        20,
                        112 + MediaQuery.viewPaddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ProfileIdentity(
                            name: user.displayName,
                            email: user.email,
                            role: user.roleString,
                            roleIcon: _getRoleIcon(user),
                            premium: user.isPremium,
                            onChangePhoto: _showProfilePictureOptions,
                            avatar: AccountAvatar(
                              displayName: user.displayName,
                              photoUrl: _profilePicturePath == null
                                  ? authProvider.googlePhotoUrl
                                  : null,
                              fallbackImage: _profilePicturePath != null
                                  ? FileImage(File(_profilePicturePath!))
                                  : null,
                              radius: 46,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ProfileColumns(
                            primary: [
                              _personalInformation(user),
                              ProfileSection(
                                title: 'Ministry assignment',
                                subtitle:
                                    'Your place in the ministry. Managed by your administrator.',
                                children: assignments.isEmpty
                                    ? [
                                        const Text(
                                          'Your assignment will appear here once it has been added.',
                                        ),
                                      ]
                                    : assignments,
                              ),
                              if (user.canManageMissions())
                                ProfileSection(
                                  title: 'Administration',
                                  subtitle:
                                      'Tools for the people and ministry you lead.',
                                  children: [
                                    ProfileDetail(
                                      label: 'Management',
                                      value: 'Admin dashboard',
                                      icon: Icons.admin_panel_settings_outlined,
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppConstants.routeAdmin,
                                      ),
                                    ),
                                    ProfileDetail(
                                      label: 'Maintenance',
                                      value: 'Admin utilities',
                                      icon: Icons.tune_rounded,
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppConstants.routeAdminUtilities,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                            secondary: [
                              _appearancePreferences(),
                              ProfileSection(
                                title: 'Security',
                                subtitle: 'Keep access to your account secure.',
                                children: [
                                  ProfileDetail(
                                    label: 'Password',
                                    value: 'Change password',
                                    icon: Icons.lock_outline_rounded,
                                    onTap: _changePassword,
                                  ),
                                  ProfileDetail(
                                    label: 'Account recovery',
                                    value: 'Send a password reset email',
                                    icon: Icons.mark_email_read_outlined,
                                    onTap: _resetPassword,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          Divider(
                            color: theme.colorScheme.primary.withAlpha(30),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 20,
                            runSpacing: 16,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PastorPro',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      letterSpacing: -0.3,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Digital Ministry Platform · v${AppConstants.appVersion}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: theme.colorScheme.error,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                ),
                                onPressed: () => _handleLogout(context),
                                icon: const Icon(
                                  Icons.logout_rounded,
                                  size: 18,
                                ),
                                label: const Text('Sign out'),
                              ),
                            ],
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
      ),
    );
  }

  Widget _personalInformation(UserModel user) {
    return ProfileSection(
      title: 'Personal information',
      subtitle: 'The details people in your ministry see.',
      children: [
        if (_isEditing)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _displayNameController,
                autofocus: true,
                enabled: !_isLoading,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_isLoading) _saveProfile();
                },
                decoration: const InputDecoration(
                  labelText: 'Display name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _isLoading
                        ? null
                        : () => setState(() => _isEditing = false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _isLoading ? null : _saveProfile,
                    icon: _isLoading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Save changes'),
                  ),
                ],
              ),
            ],
          )
        else
          ProfileDetail(
            label: 'Display name',
            value: user.displayName,
            icon: Icons.person_outline_rounded,
            trailing: IconButton(
              tooltip: 'Edit display name',
              icon: const Icon(Icons.edit_outlined, size: 19),
              onPressed: () => setState(() {
                _displayNameController.text = user.displayName;
                _isEditing = true;
              }),
            ),
          ),
        ProfileDetail(
          label: 'Email address',
          value: user.email,
          icon: Icons.alternate_email_rounded,
        ),
      ],
    );
  }

  Widget _appearancePreferences() {
    return Consumer<ThemeProvider>(
      builder: (context, preferences, _) {
        return ProfileSection(
          title: 'Make it yours',
          subtitle: 'A comfortable space for your everyday work.',
          children: [
            ProfileDetail(
              label: 'Display theme',
              value: preferences.isDarkMode
                  ? 'Dark appearance'
                  : 'Light appearance',
              icon: preferences.isDarkMode
                  ? Icons.dark_mode_outlined
                  : Icons.light_mode_outlined,
              trailing: Switch(
                value: preferences.isDarkMode,
                onChanged: preferences.toggleDarkMode,
              ),
            ),
            ProfileDetail(
              label: 'Accent color',
              value: 'Your signature palette',
              icon: Icons.palette_outlined,
              trailing: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: preferences.primaryColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withAlpha(25),
                    width: 3,
                  ),
                ),
              ),
              onTap: () => _showColorPicker(context, preferences),
            ),
            ProfileDetail(
              label: 'More preferences',
              value: 'Fonts, text size & more',
              icon: Icons.tune_rounded,
              onTap: () =>
                  Navigator.pushNamed(context, AppConstants.routeSettings),
            ),
          ],
        );
      },
    );
  }

  void _showColorPicker(BuildContext context, ThemeProvider themeProvider) {
    final List<Color> predefinedColors = [
      const Color(0xFF1A4870), // Navy Blue (Default)
      const Color(0xFF2E7D32), // Green
      const Color(0xFFD32F2F), // Red
      const Color(0xFF7B1FA2), // Purple
      const Color(0xFFE64A19), // Deep Orange
      const Color(0xFF0288D1), // Light Blue
      const Color(0xFFC2185B), // Pink
      const Color(0xFF5D4037), // Brown
      const Color(0xFF455A64), // Blue Grey
      const Color(0xFF00796B), // Teal
      const Color(0xFFF57C00), // Orange
      const Color(0xFF1976D2), // Blue
    ];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white24
                        : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Choose Primary Color',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: predefinedColors.map((color) {
                  final isSelected =
                      color.toARGB32() == themeProvider.primaryColor.toARGB32();
                  return GestureDetector(
                    onTap: () {
                      themeProvider.setPrimaryColor(color);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Primary color updated!'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white
                                    : Colors.black)
                              : (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white24
                                    : Colors.grey.shade300),
                          width: isSelected ? 4 : 2,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.5),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                      child: isSelected
                          ? Icon(
                              Icons.check,
                              color: Theme.of(context).cardColor,
                              size: 32,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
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
}
