// lib/services/user_management_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pastor_report/models/user_model.dart';

class UserManagementService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Get all users (Stream)
  Stream<List<UserModel>> getUsersStream() {
    return _firestore
        .collection('users')
        .orderBy('displayName')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return UserModel.fromMap(doc.data(), doc.id);
      }).toList();
    });
  }

  // Get all users (one-time fetch) with configurable limit
  Future<List<UserModel>> getUsers({int? limit}) async {
    try {
      Query query = _firestore.collection('users').orderBy('displayName');
      if (limit != null) {
        query = query.limit(limit);
      }
      
      final snapshot = await query.get();

      return snapshot.docs.map((doc) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }).toList();
    } catch (e) {
      throw 'Failed to fetch users: $e';
    }
  }

  // Get several users by uid in one round trip — e.g. resolving the pastor
  // names behind a batch of activity reports. Admin/Super Admin only: the
  // `in` query doesn't constrain by mission, so Firestore rules only pass
  // it for callers whose access isn't mission-scoped.
  Future<List<UserModel>> getUsersByIds(List<String> uids) async {
    if (uids.isEmpty) return [];
    try {
      final results = <UserModel>[];
      // Firestore caps a `whereIn` query at 30 values.
      for (var i = 0; i < uids.length; i += 30) {
        final chunk = uids.sublist(i, i + 30 > uids.length ? uids.length : i + 30);
        final snapshot = await _firestore
            .collection('users')
            .where(FieldPath.documentId, whereIn: chunk)
            .get();
        results.addAll(snapshot.docs.map((doc) => UserModel.fromMap(doc.data(), doc.id)));
      }
      return results;
    } catch (e) {
      throw 'Failed to fetch users: $e';
    }
  }

  // Get every user belonging to one mission — used by mission-scoped
  // leadership roles to resolve pastor names, since they can't use the
  // unconstrained `getUsersByIds` lookup above.
  Future<List<UserModel>> getUsersByMission(String missionId) async {
    try {
      final snapshot = await _firestore.collection('users').where('mission', isEqualTo: missionId).get();
      return snapshot.docs.map((doc) => UserModel.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      throw 'Failed to fetch mission users: $e';
    }
  }

  // Get single user
  Future<UserModel?> getUser(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        return UserModel.fromMap(doc.data()!, doc.id);
      }
      return null;
    } catch (e) {
      throw 'Failed to fetch user: $e';
    }
  }

  // Get current logged in user
  Future<UserModel?> getCurrentUser() async {
    try {
      final User? firebaseUser = _auth.currentUser;
      if (firebaseUser == null) {
        return null;
      }

      return await getUser(firebaseUser.uid);
    } catch (e) {
      throw 'Failed to fetch current user: $e';
    }
  }

  // Update user profile
  Future<void> updateUserProfile({
    required String uid,
    String? displayName,
    String? email,
    String? mission,
    String? district,
    String? region,
    String? role,
  }) async {
    try {
      final Map<String, dynamic> updates = {};

      if (displayName != null) {
        updates['displayName'] = displayName;
        // Also update Firebase Auth display name
        await _auth.currentUser?.updateDisplayName(displayName);
      }

      if (email != null) {
        updates['email'] = email;
      }

      if (mission != null) {
        updates['mission'] = mission;
      }

      if (district != null) {
        updates['district'] = district;
      }

      if (region != null) {
        updates['region'] = region;
      }

      if (role != null) {
        updates['roleTitle'] = role;

        // Also update userRole if the role is Church Treasurer
        if (role == 'Church Treasurer') {
          updates['userRole'] = UserRole.churchTreasurer.name;
          updates['isAdmin'] = false;
          updates['isMissionAdmin'] = false;
          updates['isEditor'] = false;
        }
      }

      if (updates.isNotEmpty) {
        updates['updatedAt'] = FieldValue.serverTimestamp();
        await _firestore.collection('users').doc(uid).update(updates);
      }
    } catch (e) {
      throw 'Failed to update profile: $e';
    }
  }

  // Toggle admin status (legacy method - for backward compatibility)
  Future<void> toggleAdminStatus(String uid, bool isAdmin) async {
    try {
      if (isAdmin) {
        await updateUserRole(uid: uid, newRole: UserRole.admin);
      } else {
        await updateUserRole(uid: uid, newRole: UserRole.user);
      }
    } catch (e) {
      throw 'Failed to update admin status: $e';
    }
  }

  // Update user role using new role system
  Future<void> updateUserRole({
    required String uid,
    required UserRole newRole,
  }) async {
    try {
      // One write, not two: a second .update() with its own missing
      // updatedAt would be denied by the rules, and splitting the write
      // risked leaving userRole and the legacy flags inconsistent anyway.
      await _firestore.collection('users').doc(uid).update({
        'userRole': newRole.name,
        'isAdmin': newRole == UserRole.admin || newRole == UserRole.superAdmin,
        'isMissionAdmin': newRole == UserRole.missionAdmin,
        'isEditor': newRole == UserRole.editor,
        'isChurchTreasurer': newRole == UserRole.churchTreasurer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw 'Failed to update user role: $e';
    }
  }

  // Every Google sign-in still awaiting a decision, for a global admin/
  // super admin — they can act on any of them regardless of mission. Once
  // approved or rejected, approvalStatus moves off 'pending' and it drops
  // out of this.
  Stream<List<UserModel>> streamAllPendingApproval() {
    return _firestore
        .collection('users')
        .where('approvalStatus', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => UserModel.fromMap(doc.data(), doc.id)).toList());
  }

  // Unclaimed sign-ins (no mission assigned yet) — a mission admin can see
  // these from any mission in order to approve (claiming into their own
  // mission) or reject one.
  Stream<List<UserModel>> streamUnclaimedPendingApproval() {
    return _firestore
        .collection('users')
        .where('mission', isEqualTo: '')
        .where('approvalStatus', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => UserModel.fromMap(doc.data(), doc.id)).toList());
  }

  // Sign-ins already tagged to a mission admin's own mission but still
  // awaiting a decision (accounts that picked a mission before this flow
  // moved mission assignment to the admin).
  Stream<List<UserModel>> streamPendingApprovalForMission(String missionId) {
    return _firestore
        .collection('users')
        .where('mission', isEqualTo: missionId)
        .where('approvalStatus', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => UserModel.fromMap(doc.data(), doc.id)).toList());
  }

  // Approve a pending Google sign-in, assigning its mission (and optionally
  // district/region/role) at the same time — the account never goes
  // through Mission Selection or Onboarding itself, so this is the one
  // place those get set.
  Future<void> approveUser({
    required String uid,
    required String approvedByUid,
    required String missionId,
    String? districtId,
    String? regionId,
    UserRole? userRole,
  }) async {
    try {
      final updates = <String, dynamic>{
        'mission': missionId,
        'isActive': true,
        'isApproved': true,
        'approvalStatus': 'approved',
        'onboardingCompleted': true,
        'approvedAt': Timestamp.now(),
        'approvedBy': approvedByUid,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (districtId != null && districtId.isNotEmpty) {
        updates['district'] = districtId;
      }
      if (regionId != null && regionId.isNotEmpty) {
        updates['region'] = regionId;
      }
      if (userRole != null) {
        updates['userRole'] = userRole.name;
        updates['roleTitle'] = userRole.displayName;
        updates['isAdmin'] =
            userRole == UserRole.admin || userRole == UserRole.superAdmin;
        updates['isMissionAdmin'] = userRole == UserRole.missionAdmin;
        updates['isEditor'] = userRole == UserRole.editor;
        updates['isChurchTreasurer'] = userRole == UserRole.churchTreasurer;
      }
      await _firestore.collection('users').doc(uid).update(updates);
    } catch (e) {
      throw 'Failed to approve user: $e';
    }
  }

  // Reject a pending Google sign-in. A soft status flip rather than a
  // delete, so a mission admin can do it too (deleting another user's
  // account is super-admin-only) and the decision stays auditable; the
  // account is left unclaimed (mission stays unset either way).
  Future<void> rejectUser({
    required String uid,
    required String rejectedByUid,
  }) async {
    try {
      await _firestore.collection('users').doc(uid).update({
        'isActive': false,
        'isApproved': false,
        'approvalStatus': 'rejected',
        'rejectedAt': Timestamp.now(),
        'rejectedBy': rejectedByUid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw 'Failed to reject user: $e';
    }
  }

  // Send password reset email
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (e) {
      throw 'Failed to send password reset email: $e';
    }
  }

  // Delete user (Admin only)
  // NOTE: This deletes Firestore data but NOT Firebase Auth account.
  // Firebase Auth accounts cannot be deleted from client-side code for security reasons.
  // You need to manually delete them from Firebase Console > Authentication
  Future<void> deleteUser(String uid) async {
    try {
      // Delete all Borang B reports for this user
      final borangBReports = await _firestore
          .collection('borang_b_reports')
          .where('userId', isEqualTo: uid)
          .get();

      // Delete each report in a batch
      final batch = _firestore.batch();
      for (var doc in borangBReports.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      // Delete user document from Firestore
      await _firestore.collection('users').doc(uid).delete();

      // Note: Firebase Auth account will remain. Admin must delete manually from:
      // Firebase Console > Authentication > Users
    } catch (e) {
      throw 'Failed to delete user: $e';
    }
  }

  // Update user password
  Future<void> updatePassword(String newPassword) async {
    try {
      await _auth.currentUser?.updatePassword(newPassword);
    } catch (e) {
      if (e.toString().contains('requires-recent-login')) {
        throw 'Please sign in again to update your password';
      }
      throw 'Failed to update password: $e';
    }
  }

  // Create new user (by admin)
  Future<String?> createUser({
    required String email,
    required String password,
    required String displayName,
    bool isAdmin = false,
  }) async {
    try {
      // Note: This creates a new user but doesn't sign them in
      // You might need to use Firebase Admin SDK or Cloud Functions for this in production

      // For now, we'll just create the Firestore document
      // The actual Firebase Auth user should be created via Firebase Console
      // or a Cloud Function

      final docRef = _firestore.collection('users').doc();
      await docRef.set({
        'email': email,
        'displayName': displayName,
        'isAdmin': isAdmin,
        'createdAt': FieldValue.serverTimestamp(),
      });

      return docRef.id;
    } catch (e) {
      throw 'Failed to create user: $e';
    }
  }

  // Search users by name or email
  Future<List<UserModel>> searchUsers(String query) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('displayName', isGreaterThanOrEqualTo: query)
          .where('displayName', isLessThan: '$query\uf8ff')
          .get();

      return snapshot.docs.map((doc) {
        return UserModel.fromMap(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      throw 'Failed to search users: $e';
    }
  }
}
