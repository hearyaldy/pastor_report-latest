import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/screens/mission_selection_screen.dart';
import 'package:pastor_report/utils/constants.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _controller.forward();

    // Navigate after ensuring auth is initialized
    _navigateAfterInit();
  }

  Future<void> _navigateAfterInit() async {
    // Wait for animation to complete
    await Future.delayed(const Duration(milliseconds: 2000));

    if (!mounted) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Wait for auth to finish loading if it's still initializing
    while (authProvider.isLoading) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
    }

    // Check if user is authenticated and needs onboarding
    if (authProvider.isAuthenticated && authProvider.user != null) {
      final user = authProvider.user!;

      // A pending (not-yet-approved) account without a mission yet (e.g. the
      // app was killed before they finished Mission Selection) goes back
      // there first — otherwise every Mission Admin across every mission
      // would see it as an unclaimed sign-in, instead of just the right one.
      if (!user.isApproved && (user.mission == null || user.mission!.isEmpty)) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MissionSelectionScreen()),
        );
        return;
      }

      // Otherwise, a pending account goes straight to Home, where MainScreen
      // shows the awaiting-approval notice.
      if (!user.isApproved) {
        Navigator.pushReplacementNamed(context, AppConstants.routeHome);
        return;
      }

      // Route to onboarding if not yet completed
      if (!user.onboardingCompleted) {
        Navigator.pushReplacementNamed(context, AppConstants.routeOnboarding);
        return;
      }

      Navigator.pushReplacementNamed(context, AppConstants.routeHome);
    } else {
      // User is not authenticated, show welcome screen
      Navigator.pushReplacementNamed(context, AppConstants.routeWelcome);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // App Logo/Icon
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.church,
                  size: 60,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(height: 30),
              // App Name
              const Text(
                AppConstants.appName,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Digital Ministry Platform',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 50),
              // Loading Indicator
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
