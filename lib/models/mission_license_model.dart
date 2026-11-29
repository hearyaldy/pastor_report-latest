// lib/models/mission_license_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

enum LicensePlan { standard, premium }

enum LicenseStatus { trial, active, expired, cancelled }

LicensePlan licensePlanFromName(String? name) {
  return LicensePlan.values.firstWhere((p) => p.name == name, orElse: () => LicensePlan.standard);
}

LicenseStatus licenseStatusFromName(String? name) {
  return LicenseStatus.values.firstWhere((s) => s.name == name, orElse: () => LicenseStatus.trial);
}

extension LicensePlanLabel on LicensePlan {
  String get label => this == LicensePlan.premium ? 'Premium' : 'Standard';
}

extension LicenseStatusLabel on LicenseStatus {
  String get label {
    switch (this) {
      case LicenseStatus.trial:
        return 'Trial';
      case LicenseStatus.active:
        return 'Active';
      case LicenseStatus.expired:
        return 'Expired';
      case LicenseStatus.cancelled:
        return 'Cancelled';
    }
  }
}

/// Phase 1: pure record-keeping, no feature gating. A mission with no
/// [MissionLicense] document at all is fully unaffected — this only ever
/// restricts something once a later phase decides to enforce it.
class MissionLicense {
  final String missionId;
  final LicensePlan plan;
  final LicenseStatus status;
  final String billingCycle; // 'monthly' | 'annual'
  final int churchCountAtBilling;
  final double monthlyAmount;
  final String currency;
  final DateTime? startDate;
  final DateTime? expiresAt;
  final String? notes;
  final double setupFee;
  final bool setupFeePaid;
  final String? billingEmail;
  final DateTime? updatedAt;
  final String? updatedBy;

  MissionLicense({
    required this.missionId,
    this.plan = LicensePlan.standard,
    this.status = LicenseStatus.trial,
    this.billingCycle = 'monthly',
    this.churchCountAtBilling = 0,
    this.monthlyAmount = 0,
    this.currency = 'MYR',
    this.startDate,
    this.expiresAt,
    this.notes,
    this.setupFee = 0,
    this.setupFeePaid = false,
    this.billingEmail,
    this.updatedAt,
    this.updatedBy,
  });

  factory MissionLicense.fromMap(Map<String, dynamic> map, String missionId) {
    return MissionLicense(
      missionId: missionId,
      plan: licensePlanFromName(map['plan']),
      status: licenseStatusFromName(map['status']),
      billingCycle: map['billingCycle'] ?? 'monthly',
      churchCountAtBilling: (map['churchCountAtBilling'] as num?)?.toInt() ?? 0,
      monthlyAmount: (map['monthlyAmount'] as num?)?.toDouble() ?? 0,
      currency: map['currency'] ?? 'MYR',
      startDate: (map['startDate'] as Timestamp?)?.toDate(),
      expiresAt: (map['expiresAt'] as Timestamp?)?.toDate(),
      notes: map['notes'],
      setupFee: (map['setupFee'] as num?)?.toDouble() ?? 0,
      setupFeePaid: map['setupFeePaid'] ?? false,
      billingEmail: map['billingEmail'],
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
      updatedBy: map['updatedBy'],
    );
  }

  /// Fields visible to anyone in the mission — drives the informational
  /// dashboard status card. Stored in the top-level `mission_licenses/{id}`
  /// doc. Never put amount/email/notes here; see [toBillingMap].
  Map<String, dynamic> toPublicMap() {
    return {
      'plan': plan.name,
      'status': status.name,
      'startDate': startDate != null ? Timestamp.fromDate(startDate!) : null,
      'expiresAt': expiresAt != null ? Timestamp.fromDate(expiresAt!) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// Billing-sensitive fields — stored in the `mission_licenses/{id}/billing/details`
  /// subdocument, which Firestore rules restrict to Admin/Super Admin only
  /// (not even the mission's own Mission Admin can read it).
  Map<String, dynamic> toBillingMap() {
    return {
      'billingCycle': billingCycle,
      'churchCountAtBilling': churchCountAtBilling,
      'monthlyAmount': monthlyAmount,
      'currency': currency,
      if (notes != null) 'notes': notes,
      'setupFee': setupFee,
      'setupFeePaid': setupFeePaid,
      if (billingEmail != null) 'billingEmail': billingEmail,
      'updatedAt': FieldValue.serverTimestamp(),
      if (updatedBy != null) 'updatedBy': updatedBy,
    };
  }

  int? get daysUntilExpiry => expiresAt?.difference(DateTime.now()).inDays;

  /// [monthlyAmount] holds whatever is actually charged per billing cycle —
  /// a monthly figure when billingCycle is 'monthly', or the (already
  /// ~15%-discounted) annual total when billingCycle is 'annual'. The name
  /// is legacy from before annual billing was added; this getter is the
  /// one source of truth for "what's actually due this cycle".
  double get recurringAmountDue => monthlyAmount;

  MissionLicense copyWith({
    LicensePlan? plan,
    LicenseStatus? status,
    String? billingCycle,
    int? churchCountAtBilling,
    double? monthlyAmount,
    DateTime? startDate,
    DateTime? expiresAt,
    String? notes,
    double? setupFee,
    bool? setupFeePaid,
    String? billingEmail,
    String? updatedBy,
  }) {
    return MissionLicense(
      missionId: missionId,
      plan: plan ?? this.plan,
      status: status ?? this.status,
      billingCycle: billingCycle ?? this.billingCycle,
      churchCountAtBilling: churchCountAtBilling ?? this.churchCountAtBilling,
      monthlyAmount: monthlyAmount ?? this.monthlyAmount,
      currency: currency,
      startDate: startDate ?? this.startDate,
      expiresAt: expiresAt ?? this.expiresAt,
      notes: notes ?? this.notes,
      setupFee: setupFee ?? this.setupFee,
      setupFeePaid: setupFeePaid ?? this.setupFeePaid,
      billingEmail: billingEmail ?? this.billingEmail,
      updatedAt: updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
    );
  }
}

/// Rate-per-church pricing with a floor and cap — Standard RM3/church
/// (floor RM150, cap RM800/mo), Premium RM5/church (floor RM250, cap
/// RM1,400/mo). Purely a suggestion; the admin screen can always override
/// the amount it prefills.
double suggestedMonthlyAmount({required LicensePlan plan, required int churchCount}) {
  final rate = plan == LicensePlan.premium ? 5.00 : 3.00;
  final floor = plan == LicensePlan.premium ? 250.0 : 150.0;
  final cap = plan == LicensePlan.premium ? 1400.0 : 800.0;
  return (churchCount * rate).clamp(floor, cap);
}

/// Annual billing discount (~15% off 12x the monthly rate).
double suggestedAnnualAmount({required LicensePlan plan, required int churchCount}) {
  return suggestedMonthlyAmount(plan: plan, churchCount: churchCount) * 12 * 0.85;
}

/// One-time onboarding/setup fee — data import, admin setup, training,
/// security review. Scaled by mission size, not plan tier, since
/// onboarding effort tracks the amount of data being imported.
double suggestedSetupFee({required int churchCount}) {
  return churchCount < 20 ? 1500.0 : 4000.0;
}
