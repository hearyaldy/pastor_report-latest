// lib/widgets/license_status_card.dart
import 'package:flutter/material.dart';
import 'package:pastor_report/models/mission_license_model.dart';

/// Purely informational — Phase 1 has no feature gating, so this never
/// disables or hides anything. It just tells a mission's admin what their
/// license plan/status/expiry currently is.
class LicenseStatusCard extends StatelessWidget {
  final MissionLicense license;

  const LicenseStatusCard({super.key, required this.license});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHealthy =
        license.status == LicenseStatus.active || license.status == LicenseStatus.trial;
    final color = isHealthy ? Colors.green.shade700 : Colors.red.shade700;
    final days = license.daysUntilExpiry;

    String subtitle;
    if (license.status == LicenseStatus.expired) {
      subtitle = 'Expired — renewal pending';
    } else if (days != null) {
      subtitle = days >= 0 ? 'Expires in $days day(s)' : 'Expired ${-days} day(s) ago';
    } else {
      subtitle = 'No expiry date set';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.verified_outlined, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${license.plan.label} · ${license.status.label}',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(color: color, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
