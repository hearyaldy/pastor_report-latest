// lib/providers/mission_license_provider.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:pastor_report/models/mission_license_model.dart';
import 'package:pastor_report/services/mission_license_service.dart';

class MissionLicenseProvider with ChangeNotifier {
  final MissionLicenseService _service = MissionLicenseService();

  MissionLicense? _ownLicense;
  StreamSubscription<MissionLicense?>? _ownSub;

  List<MissionLicense> _allLicenses = [];
  bool _isLoadingAll = false;
  StreamSubscription<List<MissionLicense>>? _allSub;

  MissionLicense? get ownLicense => _ownLicense;
  List<MissionLicense> get allLicenses => _allLicenses;
  bool get isLoadingAll => _isLoadingAll;

  /// True once the mission's license has lapsed — Phase 2 gate for new
  /// report submissions (viewing/editing existing reports stays allowed).
  /// A mission with no license document at all is unaffected, matching
  /// Phase 1's "no doc = unaffected, not free tier" rule.
  bool get blocksNewSubmissions {
    final license = _ownLicense;
    return license != null &&
        (license.status == LicenseStatus.expired ||
            license.status == LicenseStatus.cancelled);
  }

  /// True only while the mission is actually paying for Premium — a lapsed
  /// Premium license falls back to Standard-tier restrictions, it doesn't
  /// keep Premium perks for free.
  bool get hasPremium {
    final license = _ownLicense;
    return license != null &&
        license.plan == LicensePlan.premium &&
        (license.status == LicenseStatus.active ||
            license.status == LicenseStatus.trial);
  }

  /// For the signed-in user's own mission — drives the informational
  /// status card. No-op (and no card shown) if the mission has no license
  /// document at all.
  void listenOwnMission(String? missionId) {
    _ownSub?.cancel();
    if (missionId == null || missionId.isEmpty) {
      _ownLicense = null;
      notifyListeners();
      return;
    }
    _ownSub = _service.streamLicense(missionId).listen((license) {
      _ownLicense = license;
      notifyListeners();
    });
  }

  /// Super-Admin-only: every mission that has a license document.
  void listenAll() {
    _isLoadingAll = true;
    notifyListeners();
    _allSub?.cancel();
    _allSub = _service.streamAllLicenses().listen((licenses) {
      _allLicenses = licenses;
      _isLoadingAll = false;
      notifyListeners();
    });
  }

  Future<void> upsertLicense(MissionLicense license) {
    return _service.upsertLicense(license);
  }

  @override
  void dispose() {
    _ownSub?.cancel();
    _allSub?.cancel();
    super.dispose();
  }
}
