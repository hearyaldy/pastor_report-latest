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
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
      updatedBy: map['updatedBy'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'plan': plan.name,
      'status': status.name,
      'billingCycle': billingCycle,
      'churchCountAtBilling': churchCountAtBilling,
      'monthlyAmount': monthlyAmount,
      'currency': currency,
      'startDate': startDate != null ? Timestamp.fromDate(startDate!) : null,
      'expiresAt': expiresAt != null ? Timestamp.fromDate(expiresAt!) : null,
      if (notes != null) 'notes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
      if (updatedBy != null) 'updatedBy': updatedBy,
    };
  }

  int? get daysUntilExpiry => expiresAt?.difference(DateTime.now()).inDays;

  MissionLicense copyWith({
    LicensePlan? plan,
    LicenseStatus? status,
    String? billingCycle,
    int? churchCountAtBilling,
    double? monthlyAmount,
    DateTime? startDate,
    DateTime? expiresAt,
    String? notes,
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
      updatedAt: updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
    );
  }
}

/// Rate-per-church pricing with a floor and cap, per the agreed proposal:
/// Standard RM2/church (floor RM80, cap RM500), Premium RM3.50/church
/// (floor RM150, cap RM900) — monthly. Purely a suggestion; the admin
/// screen can always override the amount it prefills.
double suggestedMonthlyAmount({required LicensePlan plan, required int churchCount}) {
  final rate = plan == LicensePlan.premium ? 3.50 : 2.00;
  final floor = plan == LicensePlan.premium ? 150.0 : 80.0;
  final cap = plan == LicensePlan.premium ? 900.0 : 500.0;
  return (churchCount * rate).clamp(floor, cap);
}
