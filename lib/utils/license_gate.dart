// lib/utils/license_gate.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';

/// Shared gates for Phase 2 mission-license enforcement. Both check the
/// mission license Firestore rules independently enforce server-side
/// (firestore.rules), so these are a UX convenience, not the real security
/// boundary — a blocked write is rejected by rules even if the UI is
/// bypassed. Admin/Super Admin always bypass both gates, matching how
/// isAdmin() already bypasses every other restriction in this app.
Future<bool> canSubmitNewReport(BuildContext context) async {
  final user = context.read<AuthProvider>().user;
  if (user != null && user.canManageUsers()) return true;

  final blocked = context.read<MissionLicenseProvider>().blocksNewSubmissions;
  if (!blocked) return true;

  if (!context.mounted) return false;
  await _showGateDialog(
    context,
    title: 'License Expired',
    message:
        "Your mission's license has expired. Contact your Mission Admin to "
        'renew before submitting new reports. Existing reports can still be '
        'viewed and edited.',
  );
  return false;
}

/// Gate for an action reserved for the Premium plan tier.
Future<bool> requiresPremium(
  BuildContext context, {
  required String featureName,
}) async {
  final user = context.read<AuthProvider>().user;
  if (user != null && user.canManageUsers()) return true;

  final hasPremium = context.read<MissionLicenseProvider>().hasPremium;
  if (hasPremium) return true;

  if (!context.mounted) return false;
  await _showGateDialog(
    context,
    title: 'Premium Feature',
    message:
        '$featureName is a Premium feature. Contact your Mission Admin to '
        'upgrade your mission\'s plan to use it.',
  );
  return false;
}

Future<void> _showGateDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(
        Icons.lock_outline,
        size: 48,
        color: Theme.of(context).colorScheme.error,
      ),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(message, textAlign: TextAlign.center),
      actions: [
        Center(
          child: TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ),
      ],
    ),
  );
}
