// lib/screens/pending_approval_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/widgets/auth/auth_flow_layout.dart';

/// Shown in place of the dashboard while a Google sign-in account is
/// waiting for an admin to approve it. MainScreen hides app navigation
/// until the account is approved.
class PendingApprovalScreen extends StatefulWidget {
  const PendingApprovalScreen({super.key});

  @override
  State<PendingApprovalScreen> createState() => _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends State<PendingApprovalScreen> {
  bool _isRefreshing = false;
  bool _hasChecked = false;

  Future<void> _refreshStatus() async {
    setState(() {
      _isRefreshing = true;
      _hasChecked = false;
    });
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    try {
      await authProvider.refreshUser();
      if (authProvider.errorMessage != null) {
        throw StateError('Could not refresh account');
      }
      if (!mounted) return;
      setState(() => _hasChecked = true);
      if (authProvider.user?.isApproved == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Your account has been approved!'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t check your status. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.user;
    final isRejected = user?.isRejected ?? false;
    final statusColor = isRejected
        ? colors.error
        : theme.brightness == Brightness.dark
        ? const Color(0xFFF1C66B)
        : const Color(0xFF88600D);

    return AuthFlowLayout(
      showCard: false,
      title: isRejected ? 'Account not approved' : 'You’re almost there',
      subtitle: isRejected
          ? 'Your request wasn’t approved. Please contact your Mission Admin '
                'to discuss the next steps.'
          : 'Thanks for joining, ${user?.displayName ?? 'there'}. '
                'Your Mission Admin will review your account before you get full access.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor.withAlpha(20),
                  ),
                  child: Icon(
                    isRejected
                        ? Icons.person_off_outlined
                        : Icons.hourglass_top_rounded,
                    size: 36,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isRejected ? 'Review complete' : 'Awaiting approval',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  user?.email ?? 'Your account',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            isRejected ? 'Need help?' : 'What happens next?',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isRejected
                ? 'Your Mission Admin can provide more details about this decision.'
                : 'Once approved, you’ll be able to access your reports and mission '
                      'data. You can check your status below.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.6,
              color: colors.onSurfaceVariant,
            ),
          ),
          if (!isRejected) ...[
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.support_agent_outlined,
                  size: 20,
                  color: statusColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Still waiting after 24 hours? Please contact your Mission '
                    'Admin for help with your request.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.6,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: FilledButton.icon(
                onPressed: _isRefreshing ? null : _refreshStatus,
                icon: _isRefreshing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
                label: Text(
                  _isRefreshing ? 'Checking status…' : 'Check approval status',
                ),
              ),
            ),
            if (_hasChecked) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  'Status checked. Your request is still awaiting review.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _isRefreshing
                ? null
                : () async {
                    await authProvider.signOut();
                    if (!context.mounted) return;
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      AppConstants.routeWelcome,
                      (route) => false,
                    );
                  },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
