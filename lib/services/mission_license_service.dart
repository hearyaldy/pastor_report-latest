// lib/services/mission_license_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pastor_report/models/mission_license_model.dart';

class MissionLicenseService {
  static final MissionLicenseService instance = MissionLicenseService._internal();
  factory MissionLicenseService() => instance;
  MissionLicenseService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collection = 'mission_licenses';

  Future<MissionLicense?> getLicense(String missionId) async {
    final doc = await _firestore.collection(_collection).doc(missionId).get();
    if (!doc.exists) return null;
    return MissionLicense.fromMap(doc.data()!, missionId);
  }

  Stream<MissionLicense?> streamLicense(String missionId) {
    return _firestore.collection(_collection).doc(missionId).snapshots().map(
          (doc) => doc.exists ? MissionLicense.fromMap(doc.data()!, missionId) : null,
        );
  }

  /// All mission_licenses documents that exist — missions with no document
  /// simply don't appear here (Phase 1: no doc = unaffected, not "free tier").
  Stream<List<MissionLicense>> streamAllLicenses() {
    return _firestore.collection(_collection).snapshots().map(
          (snap) => snap.docs.map((d) => MissionLicense.fromMap(d.data(), d.id)).toList(),
        );
  }

  Future<void> upsertLicense(MissionLicense license) async {
    await _firestore
        .collection(_collection)
        .doc(license.missionId)
        .set(license.toMap(), SetOptions(merge: true));
  }
}
