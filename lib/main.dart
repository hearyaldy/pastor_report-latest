// lib/main.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/theme_provider.dart';
import 'package:pastor_report/providers/mission_provider.dart';
import 'package:pastor_report/providers/union_provider.dart';
import 'package:pastor_report/providers/quarterly_department_report_provider.dart';
import 'package:pastor_report/providers/department_report_template_provider.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';
import 'package:pastor_report/services/cache_service.dart';
import 'package:pastor_report/services/activity_storage_service.dart';
import 'package:pastor_report/services/settings_service.dart';
import 'package:pastor_report/models/activity_model.dart';
import 'package:pastor_report/screens/splash_screen.dart';
import 'package:pastor_report/screens/welcome_screen.dart';
import 'package:pastor_report/screens/main_screen.dart';
import 'package:pastor_report/screens/simplified_registration_screen.dart';
import 'package:pastor_report/screens/comprehensive_onboarding_screen.dart';
import 'package:pastor_report/screens/settings_screen.dart';
import 'package:pastor_report/screens/admin_dashboard_improved.dart';
import 'package:pastor_report/screens/admin_utilities_screen.dart';
import 'package:pastor_report/screens/inapp_webview_screen.dart';
import 'package:pastor_report/screens/mission_management_screen.dart';
import 'package:pastor_report/screens/activities_list_screen.dart';
import 'package:pastor_report/screens/add_edit_activity_screen.dart';
import 'package:pastor_report/screens/departments_list_screen.dart';
import 'package:pastor_report/screens/todos_screen.dart';
import 'package:pastor_report/screens/appointments_screen.dart';
import 'package:pastor_report/screens/events_screen.dart';
import 'package:pastor_report/screens/calendar_screen.dart';
import 'package:pastor_report/screens/borang_b_screen.dart';
import 'package:pastor_report/screens/borang_b_preview_screen.dart';
import 'package:pastor_report/screens/borang_b_list_screen.dart';
import 'package:pastor_report/screens/all_borang_b_reports_screen.dart';
import 'package:pastor_report/screens/ministerial_secretary_dashboard.dart';
import 'package:pastor_report/screens/my_ministry_screen.dart';
import 'package:pastor_report/screens/staff_management_screen.dart';
import 'package:pastor_report/screens/global_events_management_screen.dart';
import 'package:pastor_report/screens/about_screen.dart';
import 'package:pastor_report/screens/department_reports/quarterly_reports_screen.dart';
import 'package:pastor_report/screens/union_management_screen.dart';
import 'package:pastor_report/screens/admin/department_template_list_screen.dart';
import 'package:pastor_report/screens/admin/mission_license_list_screen.dart';
import 'package:pastor_report/services/todo_storage_service.dart';
import 'package:pastor_report/services/appointment_storage_service.dart';
import 'package:pastor_report/services/event_service.dart';
import 'package:pastor_report/services/role_service.dart';
import 'package:pastor_report/services/church_storage_service.dart';
import 'package:pastor_report/services/team_member_storage_service.dart';
import 'package:pastor_report/utils/constants.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Enable Firestore offline persistence and caching
  await _enableFirestoreCache();

  // Initialize cache service
  await CacheService.instance.initialize();

  // Initialize activity storage service
  await ActivityStorageService.instance.initialize();

  // Initialize settings service
  await SettingsService.instance.initialize();

  // Initialize todo, appointment, and event services
  await TodoStorageService.instance.initialize();
  await AppointmentStorageService.instance.initialize();
  await EventService.instance.initialize();

  // Initialize Church and Team Member services
  await ChurchStorageService.instance.initialize();
  await TeamMemberStorageService.instance.initialize();

  // Initialize SuperAdmin (heary@hopetv.asia) — runs in the background so a
  // slow/unreachable Firestore connection can't block app startup.
  unawaited(RoleService.instance.initializeSuperAdmin());

  runApp(const PastorReportApp());
}

/// Enable Firestore caching to reduce reads
Future<void> _enableFirestoreCache() async {
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (e) {
    debugPrint('Failed to enable Firestore caching: $e');
  }
}

class PastorReportApp extends StatelessWidget {
  const PastorReportApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => MissionProvider()..initialize()),
        ChangeNotifierProvider(create: (_) => UnionProvider()),
        ChangeNotifierProvider(create: (_) => QuarterlyDepartmentReportProvider()),
        ChangeNotifierProvider(create: (_) => DepartmentReportTemplateProvider()),
        ChangeNotifierProvider(create: (_) => MissionLicenseProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: themeProvider.getThemeData(),
            themeMode: themeProvider.themeMode,
            initialRoute: AppConstants.routeSplash,
            routes: {
              AppConstants.routeSplash: (context) => const SplashScreen(),
              AppConstants.routeWelcome: (context) => const WelcomeScreen(),
              AppConstants.routeHome: (context) => const MainScreen(),
              AppConstants.routeLogin: (context) => const WelcomeScreen(),
              AppConstants.routeRegister: (context) =>
                  const SimplifiedRegistrationScreen(),
              AppConstants.routeSettings: (context) => const SettingsScreen(),
              AppConstants.routeAdmin: (context) =>
                  const ImprovedAdminDashboard(),
              AppConstants.routeOnboarding: (context) =>
                  const ComprehensiveOnboardingScreen(),
              AppConstants.routeAdminUtilities: (context) =>
                  const AdminUtilitiesScreen(),
              AppConstants.routeMissionManagement: (context) =>
                  const MissionManagementScreen(),
              AppConstants.routeUnionManagement: (context) =>
                  const UnionManagementScreen(),
              AppConstants.routeDepartmentTemplates: (context) =>
                  const DepartmentTemplateListScreen(),
              AppConstants.routeMissionLicenses: (context) =>
                  const MissionLicenseListScreen(),
              '/activities': (context) => const ActivitiesListScreen(),
              '/add-activity': (context) => const AddEditActivityScreen(),
              '/departments': (context) => const DepartmentsListScreen(),
              '/todos': (context) => const TodosScreen(),
              '/calendar': (context) => const CalendarScreen(),
              '/appointments': (context) => const AppointmentsScreen(),
              '/events': (context) => const EventsScreen(),
              '/borang-b': (context) => const BorangBScreen(),
              '/borang-b-preview': (context) => const BorangBPreviewScreen(),
              '/borang-b-list': (context) => const BorangBListScreen(),
              '/all-borang-b-reports': (context) => const AllBorangBReportsScreen(),
              '/ministerial-secretary': (context) =>
                  const MinisterialSecretaryDashboard(),
              '/my-ministry': (context) => const MyMinistryScreen(),
              '/quarterly-reports': (context) => const QuarterlyReportsScreen(),
              '/staff-management': (context) => const StaffManagementScreen(),
              '/global-events': (context) => const GlobalEventsManagementScreen(),
              AppConstants.routeAbout: (context) => const AboutScreen(),
            },
            onGenerateRoute: (settings) {
              if (settings.name == '/edit-activity') {
                final activity = settings.arguments as Activity?;
                return MaterialPageRoute(
                  builder: (context) =>
                      AddEditActivityScreen(activity: activity),
                );
              }
              if (settings.name == AppConstants.routeInAppWebView) {
                final args = settings.arguments as Map<String, String>;
                return MaterialPageRoute(
                  builder: (context) => InAppWebViewScreen(
                    initialUrl: args['url']!,
                    initialDepartmentName: args['departmentName']!,
                    departments: const [],
                  ),
                );
              }
              return null;
            },
          );
        },
      ),
    );
  }
}
