// lib/services/role_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pastor_report/models/user_model.dart';

class RoleService {
  static final RoleService instance = RoleService._internal();
  factory RoleService() => instance;
  RoleService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String _usersCollection = 'users';

  /// Initialize SuperAdmin (heary@hopetv.asia)
  Future<void> initializeSuperAdmin() async {
    try {
      // Find user with email heary@hopetv.asia
      final querySnapshot = await _firestore
          .collection(_usersCollection)
          .where('email', isEqualTo: 'heary@hopetv.asia')
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        final doc = querySnapshot.docs.first;
        await _firestore.collection(_usersCollection).doc(doc.id).update({
          'userRole': UserRole.superAdmin.name,
          'isAdmin': true,
          'isMissionAdmin': false,
          'isEditor': false,
          'role': UserRole.superAdmin.displayName,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      // Silently fail - user might not exist yet
    }
  }
}
