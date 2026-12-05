// lib/screens/settings_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/providers/theme_provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/screens/comprehensive_onboarding_screen.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:pastor_report/widgets/profile_design.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _fontSize = 'Normal';
  String _fontFamily = 'Default';

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    return NavigationPageSurface(
      pattern: LineBackgroundPattern.standard,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          maxWidth: 1080,
          child: CustomScrollView(
            slivers: [
              NavigationPageHeader(
                title: 'App Settings',
                subtitle: 'Customize how PastorPro looks and works for you.',
                icon: Icons.settings_outlined,
                onBack: () => Navigator.pop(context),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  0,
                  20,
                  32 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                sliver: SliverToBoxAdapter(
                  child: ProfileColumns(
                    primary: [
                      _appearanceSection(),
                      if (authProvider.user?.userRole case final userRole?)
                        _organizationSection(userRole),
                    ],
                    secondary: [_aboutSection(), _legalSection()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appearanceSection() {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        return ProfileSection(
          title: 'Appearance',
          subtitle: 'Make the app feel like yours.',
          children: [
            ProfileDetail(
              label: 'Display theme',
              value: themeProvider.isDarkMode
                  ? 'Dark appearance'
                  : 'Light appearance',
              icon: themeProvider.isDarkMode
                  ? Icons.dark_mode_outlined
                  : Icons.light_mode_outlined,
              trailing: Switch(
                value: themeProvider.isDarkMode,
                onChanged: (bool value) {
                  themeProvider.toggleDarkMode(value);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        value ? 'Dark mode enabled' : 'Light mode enabled',
                      ),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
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
                  color: themeProvider.primaryColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withAlpha(25),
                    width: 3,
                  ),
                ),
              ),
              onTap: () => _showColorPicker(context, themeProvider),
            ),
            ProfileDetail(
              label: 'Font size',
              value: 'Adjust text size throughout the app',
              icon: Icons.format_size_rounded,
              trailing: DropdownButton<String>(
                value: _fontSize,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'Small', child: Text('Small')),
                  DropdownMenuItem(value: 'Normal', child: Text('Normal')),
                  DropdownMenuItem(value: 'Large', child: Text('Large')),
                ],
                onChanged: (String? value) {
                  setState(() => _fontSize = value ?? 'Normal');
                  // TODO: Implement font size change
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Font size: $value - Coming soon!'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ),
            ProfileDetail(
              label: 'Font family',
              value: 'Choose your preferred font style',
              icon: Icons.font_download_outlined,
              trailing: DropdownButton<String>(
                value: _fontFamily,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'Default', child: Text('Default')),
                  DropdownMenuItem(value: 'Roboto', child: Text('Roboto')),
                  DropdownMenuItem(value: 'OpenSans', child: Text('Open Sans')),
                ],
                onChanged: (String? value) {
                  setState(() => _fontFamily = value ?? 'Default');
                  // TODO: Implement font family change
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Font: $value - Coming soon!'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _organizationSection(UserRole userRole) {
    String cardTitle;
    String listTitle;
    String subtitle;

    switch (userRole) {
      case UserRole.superAdmin:
        cardTitle = 'Admin settings';
        listTitle = 'Manage organizational hierarchy';
        subtitle = 'Manage regions, districts, and churches';
        break;
      case UserRole.admin:
      case UserRole.missionAdmin:
        cardTitle = 'Organization management';
        listTitle = 'Manage organization';
        subtitle = 'Update regions, districts, and churches in your mission';
        break;
      case UserRole.districtPastor:
        cardTitle = 'District management';
        listTitle = 'Manage district';
        subtitle = 'Update churches and financial reports in your district';
        break;
      default:
        cardTitle = 'Profile settings';
        listTitle = 'Update profile';
        subtitle = 'Complete or update your profile information';
        break;
    }

    return ProfileSection(
      title: cardTitle,
      subtitle: 'Keep your ministry structure up to date.',
      children: [
        ProfileDetail(
          label: listTitle,
          value: subtitle,
          icon: Icons.admin_panel_settings_outlined,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const ComprehensiveOnboardingScreen(),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _aboutSection() {
    return ProfileSection(
      title: 'About',
      subtitle: 'PastorPro at a glance.',
      children: [
        ProfileDetail(
          label: 'App information',
          value: 'Learn about PastorPro',
          icon: Icons.info_outline_rounded,
          onTap: () => Navigator.pushNamed(context, AppConstants.routeAbout),
        ),
        ProfileDetail(
          label: 'App version',
          value: AppConstants.appVersion,
          icon: Icons.new_releases_outlined,
        ),
      ],
    );
  }

  Widget _legalSection() {
    return ProfileSection(
      title: 'Legal',
      subtitle: 'Your data, your rights.',
      children: [
        ProfileDetail(
          label: 'Privacy policy',
          value: 'How we collect and use your data',
          icon: Icons.privacy_tip_outlined,
          onTap: () => _showPrivacyPolicy(context),
        ),
      ],
    );
  }

  void _showPrivacyPolicy(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.privacy_tip_outlined, color: colors.onPrimary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Privacy Policy',
                      style: TextStyle(
                        color: colors.onPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: colors.onPrimary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Effective Date: January 1, 2025',
                      style: TextStyle(
                        fontStyle: FontStyle.italic,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _PolicySection(
                      title: '1. Information We Collect',
                      body:
                          'We collect the following information when you use PastorPro:\n\n'
                          '• Account information: name and email address used for registration.\n'
                          '• Profile data: role, assigned mission, district, region, and church.\n'
                          '• Report data: pastoral activity reports (Borang B), financial reports, appointments, events, and to-do items you create.\n'
                          '• Device data: anonymous usage information to improve app performance.',
                    ),
                    _PolicySection(
                      title: '2. How We Use Your Information',
                      body:
                          'Your information is used solely to operate the PastorPro app:\n\n'
                          '• To authenticate your identity and provide role-based access.\n'
                          '• To store and display your pastoral reports and records.\n'
                          '• To allow authorised administrators to review aggregated mission reports.\n'
                          '• We do not sell, rent, or share your personal data with third parties.',
                    ),
                    _PolicySection(
                      title: '3. Data Storage & Security',
                      body:
                          'All data is stored securely in Google Firebase (Firestore and Firebase Authentication), '
                          'which is hosted in Google Cloud infrastructure. Access is controlled by Firestore '
                          'security rules that enforce role-based and mission-scoped permissions — users can '
                          'only access data relevant to their assigned mission.',
                    ),
                    _PolicySection(
                      title: '4. Data Access & Sharing',
                      body:
                          'Access to your data is limited by your role:\n\n'
                          '• Personal reports are visible only to you and authorised mission administrators.\n'
                          '• Financial reports are visible to church treasurers, district pastors, and mission admins within your mission.\n'
                          '• Super Admins have oversight access across all missions for administrative purposes only.',
                    ),
                    _PolicySection(
                      title: '5. Data Retention',
                      body:
                          'Your data is retained for as long as your account is active or as required for '
                          'church administration purposes. You may request deletion of your account and '
                          'associated data by contacting your mission administrator.',
                    ),
                    _PolicySection(
                      title: '6. Children\'s Privacy',
                      body:
                          'PastorPro is intended for use by ordained ministers, church staff, and mission '
                          'administrators. We do not knowingly collect information from individuals under 18.',
                    ),
                    _PolicySection(
                      title: '7. Changes to This Policy',
                      body:
                          'We may update this Privacy Policy from time to time. Any changes will be reflected '
                          'in the app and the effective date will be updated accordingly.',
                    ),
                    _PolicySection(
                      title: '8. Contact',
                      body:
                          'For questions about this Privacy Policy or your data, please contact your '
                          'mission administrator or email: support@haweeinc.com',
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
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
}

class _PolicySection extends StatelessWidget {
  final String title;
  final String body;

  const _PolicySection({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(body, style: const TextStyle(fontSize: 13, height: 1.5)),
        ],
      ),
    );
  }
}
