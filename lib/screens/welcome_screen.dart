import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/screens/mission_selection_screen.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/widgets/auth/auth_flow_layout.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isLoading = false;
  bool _isGoogleLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSavedEmail();
  }

  Future<void> _loadSavedEmail() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final savedEmail = await authProvider.getSavedEmail();
    if (mounted && savedEmail != null) {
      _emailController.text = savedEmail;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // After a successful Google sign-in: a first-time (pending) account has
  // no mission yet, so it's routed to Mission Selection first — without a
  // mission, every Mission Admin across every mission would see it as an
  // unclaimed sign-in, instead of just the right one. From there it lands
  // on Home, where MainScreen shows the awaiting-approval notice. Onboarding
  // is only for an already-approved account that still hasn't completed it.
  Future<void> _signInWithGoogle() async {
    setState(() => _isGoogleLoading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.signInWithGoogle();

    if (!mounted) return;
    setState(() => _isGoogleLoading = false);

    if (!success) {
      final error = authProvider.errorMessage;
      if (error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.fixed,
          ),
        );
      }
      // Null error means the user simply canceled the Google chooser.
      return;
    }

    final user = authProvider.user!;
    final needsMission =
        !user.isApproved && (user.mission == null || user.mission!.isEmpty);
    if (needsMission) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MissionSelectionScreen()),
      );
    } else if (!user.isApproved) {
      Navigator.pushReplacementNamed(context, AppConstants.routeHome);
    } else if (!user.onboardingCompleted) {
      Navigator.pushReplacementNamed(context, AppConstants.routeOnboarding);
    } else {
      Navigator.pushReplacementNamed(context, AppConstants.routeHome);
    }
  }

  Future<void> _signIn() async {
    if (_isLoading || _isGoogleLoading || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    authProvider.setRememberMe(_rememberMe);

    final success = await authProvider.signIn(
      _emailController.text.trim(),
      _passwordController.text.trim(),
    );

    if (!mounted) return;

    if (success) {
      final user = authProvider.user;
      final needsOnboarding =
          user != null && user.isApproved && !user.onboardingCompleted;
      final destination = needsOnboarding
          ? AppConstants.routeOnboarding
          : AppConstants.routeHome;
      if (Navigator.canPop(context)) {
        Navigator.pop(context, true);
      } else {
        Navigator.pushReplacementNamed(context, destination);
      }
    } else {
      setState(() => _isLoading = false);
      final error = authProvider.errorMessage ?? 'Login failed';
      final isVerificationError = error.contains('email-not-verified');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVerificationError
                ? 'Please verify your email before logging in.'
                : error,
          ),
          backgroundColor: AppTheme.error,
          behavior: SnackBarBehavior.fixed,
          duration: Duration(seconds: isVerificationError ? 8 : 4),
          action: isVerificationError
              ? SnackBarAction(
                  label: 'Resend',
                  textColor: Colors.white,
                  onPressed: () async {
                    final ap = Provider.of<AuthProvider>(
                      context,
                      listen: false,
                    );
                    final sent = await ap.resendVerificationEmail(
                      _emailController.text.trim(),
                      _passwordController.text.trim(),
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          sent
                              ? 'Verification email resent!'
                              : ap.errorMessage ?? 'Failed to resend',
                        ),
                        backgroundColor: sent
                            ? AppTheme.success
                            : AppTheme.error,
                        behavior: SnackBarBehavior.fixed,
                      ),
                    );
                  },
                )
              : null,
        ),
      );
    }
  }

  Future<void> _forgotPassword() async {
    if (_emailController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enter your email first'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.fixed,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surface,
        title: Text(
          'Reset Password',
          style: Theme.of(dialogContext).textTheme.titleLarge,
        ),
        content: Text(
          'Send password reset email to ${_emailController.text.trim()}?',
          style: Theme.of(dialogContext).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final success = await authProvider.resetPassword(
        _emailController.text.trim(),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'Password reset email sent!'
                : authProvider.errorMessage ?? 'Failed to send reset email',
          ),
          backgroundColor: success ? AppTheme.success : AppTheme.error,
          behavior: SnackBarBehavior.fixed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _isLoading || _isGoogleLoading;
    final googleAvailable =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return AuthFlowLayout(
      backgroundPattern: LineBackgroundPattern.signIn,
      showCard: false,
      showLogoWatermark: true,
      title: 'Welcome back',
      subtitle: 'Sign in to stay connected with your ministry.',
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _emailController,
                enabled: !busy,
                autofillHints: const [AutofillHints.username],
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  hintText: 'you@example.org',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your email';
                  }
                  if (!value.contains('@')) {
                    return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _passwordController,
                enabled: !busy,
                autofillHints: const [AutofillHints.password],
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _signIn(),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter your password';
                  }
                  if (value.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _rememberMe,
                        onChanged: busy
                            ? null
                            : (value) =>
                                  setState(() => _rememberMe = value ?? false),
                      ),
                      Flexible(
                        child: GestureDetector(
                          onTap: busy
                              ? null
                              : () =>
                                    setState(() => _rememberMe = !_rememberMe),
                          child: Text(
                            'Remember me',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: busy ? null : _forgotPassword,
                    child: const Text('Forgot password?'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: FilledButton(
                  onPressed: busy ? null : _signIn,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Sign in'),
                ),
              ),
              if (googleAvailable) ...[
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Flexible(
                      flex: 3,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'or continue with',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 24),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : _signInWithGoogle,
                    icon: _isGoogleLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Image.asset(
                            // Official asset includes clear space around the G.
                            'assets/images/google_sign_in.png',
                            width: 32,
                            height: 32,
                            excludeFromSemantics: true,
                          ),
                    label: const Text('Sign in with Google'),
                  ),
                ),
                const SizedBox(height: 24),
                const AuthInfoBox(
                  icon: Icons.info_outline_rounded,
                  message:
                      'First time here? Sign in with Google, choose your '
                      'mission, and your Mission Admin will review your account.',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
