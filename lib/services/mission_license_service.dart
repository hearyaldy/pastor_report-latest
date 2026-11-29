// lib/services/mission_license_service.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pastor_report/models/mission_license_model.dart';

class MissionLicenseService {
  static final MissionLicenseService instance = MissionLicenseService._internal();
  factory MissionLicenseService() => instance;
  MissionLicenseService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collection = 'mission_licenses';
  static const String _billingSubcollection = 'billing';
  static const String _billingDocId = 'details';

  DocumentReference<Map<String, dynamic>> _billingRef(String missionId) => _firestore
      .collection(_collection)
      .doc(missionId)
      .collection(_billingSubcollection)
      .doc(_billingDocId);

  /// Adds billing fields into [merged] when the caller can read them (Admin/
  /// Super Admin only, per firestore.rules) — leaves them out otherwise,
  /// since the public document alone is enough for the informational status
  /// card non-admins see.
  Future<void> _mergeBillingData(String missionId, Map<String, dynamic> merged) async {
    try {
      final billingDoc = await _billingRef(missionId).get();
      if (billingDoc.exists) merged.addAll(billingDoc.data()!);
    } catch (_) {
      // Permission denied for non-admins — expected, not an error.
    }
  }

  Future<MissionLicense?> getLicense(String missionId) async {
    final doc = await _firestore.collection(_collection).doc(missionId).get();
    if (!doc.exists) return null;
    final merged = Map<String, dynamic>.from(doc.data()!);
    await _mergeBillingData(missionId, merged);
    return MissionLicense.fromMap(merged, missionId);
  }

  /// Combines the public doc (always readable by the mission's own members)
  /// with the billing subdoc (Admin/Super Admin only). A non-admin's billing
  /// listener errors once with permission-denied, which is swallowed here —
  /// the public fields keep streaming regardless, which is all the
  /// dashboard status card needs.
  Stream<MissionLicense?> streamLicense(String missionId) {
    late StreamController<MissionLicense?> controller;
    StreamSubscription? publicSub;
    StreamSubscription? billingSub;
    Map<String, dynamic>? publicData;
    Map<String, dynamic> billingData = {};

    void emit() {
      final data = publicData;
      if (data == null) {
        controller.add(null);
      } else {
        controller.add(MissionLicense.fromMap({...data, ...billingData}, missionId));
      }
    }

    controller = StreamController<MissionLicense?>(
      onListen: () {
        publicSub = _firestore.collection(_collection).doc(missionId).snapshots().listen((doc) {
          publicData = doc.exists ? doc.data() : null;
          emit();
        });
        billingSub = _billingRef(missionId).snapshots().listen(
          (doc) {
            billingData = doc.exists ? (doc.data() ?? {}) : {};
            emit();
          },
          onError: (_) {
            // Not an admin — ignore, public-only fields still stream above.
          },
        );
      },
      onCancel: () {
        publicSub?.cancel();
        billingSub?.cancel();
      },
    );
    return controller.stream;
  }

  /// All mission_licenses documents that exist — missions with no document
  /// simply don't appear here (Phase 1: no doc = unaffected, not "free tier").
  /// Super-Admin/Admin only, including the merged-in billing figures the
  /// license management screen needs to display and edit.
  Stream<List<MissionLicense>> streamAllLicenses() {
    return _firestore.collection(_collection).snapshots().asyncMap((snap) {
      return Future.wait(snap.docs.map((d) async {
        final merged = Map<String, dynamic>.from(d.data());
        await _mergeBillingData(d.id, merged);
        return MissionLicense.fromMap(merged, d.id);
      }));
    });
  }

  Future<void> upsertLicense(MissionLicense license) async {
    final batch = _firestore.batch();
    batch.set(
      _firestore.collection(_collection).doc(license.missionId),
      license.toPublicMap(),
      SetOptions(merge: true),
    );
    batch.set(
      _billingRef(license.missionId),
      license.toBillingMap(),
      SetOptions(merge: true),
    );
    await batch.commit();
  }
}
