// lib/widgets/license_status_card.dart
import 'package:flutter/material.dart';
import 'package:pastor_report/models/mission_license_model.dart';

/// Purely informational — Phase 1 has no feature gating, so this never
/// disables or hides anything. A single discreet line (a status dot plus
/// "Plan · Status"), meant to sit right under a dashboard header's name/
/// subtitle rather than as its own card — intentionally low-key since
/// nothing here is actionable.
class LicenseStatusCard extends StatelessWidget {
  final MissionLicense license;
  final Color? foregroundColor;

  const LicenseStatusCard({super.key, required this.license, this.foregroundColor});

  @override
  Widget build(BuildContext context) {
    final isHealthy =
        license.status == LicenseStatus.active || license.status == LicenseStatus.trial;
    final dotColor = isHealthy ? Colors.greenAccent.shade400 : Colors.redAccent.shade200;
    final days = license.daysUntilExpiry;

    String label;
    if (license.status == LicenseStatus.expired) {
      label = '${license.plan.label} · Expired';
    } else if (days != null && days >= 0 && days <= 14) {
      label = '${license.plan.label} · Expires in $days day(s)';
    } else {
      label = '${license.plan.label} · ${license.status.label}';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: foregroundColor ?? Colors.white.withValues(alpha: 0.85),
            fontWeight: FontWeight.w500,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
