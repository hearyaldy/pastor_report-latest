// lib/services/auth_service.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/services/email_domain_service.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _googleSignInInitialized = false;

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Auth state changes stream
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Sign in with email and password
  Future<UserModel?> signInWithEmailPassword(
      String email, String password) async {
    try {
      UserCredential result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      User? user = result.user;
      if (user != null) {
        // Reload to get the latest emailVerified flag from Firebase
        await user.reload();
        final refreshed = _auth.currentUser;
        if (refreshed == null || !refreshed.emailVerified) {
          await _auth.signOut();
          throw 'email-not-verified';
        }
        return await getUserData(user.uid);
      }
      return null;
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      // Re-throw our own string errors unchanged
      rethrow;
    }
  }

  // Maps a React-side invite's stored role (snake_case, e.g. 'district_pastor')
  // or an already-camelCase value back to this app's UserRole. Unknown values
  // (e.g. React-only 'union_maum', which this app's enum has no equivalent
  // for) fall back to UserRole.user, same as every other legacy/cross-client
  // role reader in this app.
  UserRole _roleFromInviteValue(String value) {
    switch (value) {
      case 'super_admin':
      case 'superAdmin':
        return UserRole.superAdmin;
      case 'admin':
        return UserRole.admin;
      case 'mission_admin':
      case 'missionAdmin':
      case 'missionPresident':
        return UserRole.missionAdmin;
      case 'ministerial_secretary':
      case 'ministerialSecretary':
        return UserRole.ministerialSecretary;
      case 'director':
        return UserRole.director;
      case 'officer':
        return UserRole.officer;
      case 'editor':
        return UserRole.editor;
      case 'district_pastor':
      case 'districtPastor':
        return UserRole.districtPastor;
      case 'church_treasurer':
      case 'churchTreasurer':
        return UserRole.churchTreasurer;
      default:
        return UserRole.user;
    }
  }

  // Looks up userInvites/{email} (see PastorPro-React's src/lib/userInvites.ts
  // and firestore.rules' isInvitedCreate) before building a brand-new
  // account's initial Firestore document. An admin who pre-assigned a
  // mission/role to this email gets that assignment applied immediately,
  // already approved — skipping Mission Selection, Onboarding and the
  // pending-approval screen entirely, the one exception to "an admin assigns
  // the mission on approval" below. No invite means the normal pending shape.
  Future<Map<String, dynamic>> _buildNewAccountData({
    required String uid,
    required String email,
    required String displayName,
    String? fallbackMission,
    String? fallbackDistrict,
    String? fallbackRegion,
    String? fallbackChurchId,
  }) async {
    DocumentSnapshot? invite;
    try {
      final snap = await _firestore
          .collection('userInvites')
          .doc(email.trim().toLowerCase())
          .get();
      if (snap.exists) invite = snap;
    } catch (_) {
      // Offline or denied: fall through to the normal pending shape rather
      // than blocking account creation on an invite lookup.
    }

    if (invite != null) {
      final data = invite.data() as Map<String, dynamic>;
      final role = _roleFromInviteValue(data['userRole'] as String? ?? 'user');
      final created = <String, dynamic>{
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'userRole': role.name,
        'role': role.name,
        'roleTitle': role.displayName,
        'level': role.level,
        'isAdmin': role == UserRole.admin || role == UserRole.superAdmin,
        'isMissionAdmin': role == UserRole.missionAdmin,
        'isEditor': role == UserRole.editor,
        'isChurchTreasurer': role == UserRole.churchTreasurer,
        'isPremium': false,
        'isActive': true,
        'approvalStatus': 'approved',
        'isApproved': true,
        'mission': data['missionId'] as String? ?? '',
        'onboardingCompleted': true,
        'approvedBy': data['invitedBy'] as String? ?? '',
        'approvedAt': Timestamp.now(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      final district = data['districtId'] as String?;
      final region = data['regionId'] as String?;
      if (district != null && district.isNotEmpty) created['district'] = district;
      if (region != null && region.isNotEmpty) created['region'] = region;
      return created;
    }

    final created = <String, dynamic>{
      'uid': uid,
      'email': email,
      'displayName': displayName,
      'userRole': 'user',
      'role': 'user',
      'roleTitle': 'User',
      'level': 1,
      'isAdmin': false,
      'isPremium': false,
      'isActive': false,
      'approvalStatus': 'pending',
      'isApproved': false,
      // Explicitly empty (not just absent) so admins can query for
      // unclaimed sign-ins; an admin assigns the mission on approval.
      'mission': fallbackMission ?? '',
      'onboardingCompleted': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (fallbackDistrict != null) created['district'] = fallbackDistrict;
    if (fallbackRegion != null) created['region'] = fallbackRegion;
    if (fallbackChurchId != null) created['churchId'] = fallbackChurchId;
    return created;
  }

  // Best-effort: a lingering invite after it's been claimed is harmless (the
  // matching users/{uid} doc already exists, so it can never be re-claimed)
  // and an admin can still cancel it manually from the React invite list.
  Future<void> _consumeInvite(String email) async {
    try {
      await _firestore.collection('userInvites').doc(email.trim().toLowerCase()).delete();
    } catch (_) {
      // Ignore; see comment above.
    }
  }

  // Sign in with Google. First-time accounts are created as pending
  // (isApproved: false) and must be approved by an admin before they get
  // full access, unless the email matches a standing invite (see
  // _buildNewAccountData), in which case they are created already approved.
  Future<UserModel?> signInWithGoogle() async {
    try {
      if (!_googleSignInInitialized) {
        await GoogleSignIn.instance.initialize();
        _googleSignInInitialized = true;
      }

      final googleAccount = await GoogleSignIn.instance.authenticate();
      final idToken = googleAccount.authentication.idToken;
      if (idToken == null) {
        throw 'Google sign-in failed: missing ID token';
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final result = await _auth.signInWithCredential(credential);
      final user = result.user;
      if (user == null) return null;

      final existing = await getUserData(user.uid);
      if (existing != null) return existing;

      final displayName = googleAccount.displayName ?? googleAccount.email;
      // Hand-built, not UserModel.toMap(): the users/{userId} create rule
      // requires uid/level/isActive/createdAt/updatedAt keys and exact
      // literal values (role=='user', level==1, isActive==false, …) that
      // toMap()'s computed fields (e.g. role's display-name casing) don't
      // produce, and server timestamps toMap() can't express either.
      final createData = await _buildNewAccountData(
        uid: user.uid,
        email: googleAccount.email,
        displayName: displayName,
      );
      await _firestore.collection('users').doc(user.uid).set(createData);
      if (createData['approvalStatus'] == 'approved') {
        await _consumeInvite(googleAccount.email);
      }

      return UserModel.fromMap(createData, user.uid);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw 'Google sign-in failed: ${e.description ?? e.code}';
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      rethrow;
    }
  }

  // Resend verification email — signs in, sends email, then signs back out
  Future<void> resendVerificationEmail(String email, String password) async {
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = result.user;
      if (user != null && !user.emailVerified) {
        await user.sendEmailVerification();
      }
      await _auth.signOut();
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      rethrow;
    }
  }

  // Register with email and password. Unified with Google sign-in: every
  // self-registration starts pending admin approval, as a plain 'user' —
  // an admin assigns the actual role (and mission/district, if not already
  // picked here) when approving, the same as a Google sign-in.
  Future<UserModel?> registerWithEmailPassword({
    required String email,
    required String password,
    required String displayName,
    UserRole userRole = UserRole.user,
    String? mission,
    String? district,
    String? region,
    String? role,
    String? churchId,
  }) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final allowedDomains = await EmailDomainService.instance.getDomains();
      final isAllowedDomain = allowedDomains.any(
        (domain) => normalizedEmail.endsWith('@${domain.toLowerCase()}'),
      );

      if (!isAllowedDomain) {
        throw 'Please use an organization email address';
      }

      UserCredential result = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );

      User? user = result.user;
      if (user != null) {
        // Hand-built, not UserModel.toMap(): the users/{userId} create rule
        // requires uid/level/isActive/createdAt/updatedAt keys and exact
        // literal values (role=='user', level==1, isActive==false, …) for
        // every self-registration, the same as a Google sign-in. A matching
        // userInvites/{email} takes priority over the self-selected
        // mission/district/region/churchId below, same as Google sign-in.
        final createData = await _buildNewAccountData(
          uid: user.uid,
          email: normalizedEmail,
          displayName: displayName,
          fallbackMission: mission,
          fallbackDistrict: district,
          fallbackRegion: region,
          fallbackChurchId: churchId,
        );

        await _firestore.collection('users').doc(user.uid).set(createData);
        final invited = createData['approvalStatus'] == 'approved';
        if (invited) await _consumeInvite(normalizedEmail);

        // Update display name in Firebase Auth
        await user.updateDisplayName(displayName);

        // Send email verification — user must verify before logging in
        await user.sendEmailVerification();

        // Sign out immediately so the app stays on the login screen
        await _auth.signOut();

        return UserModel(
          uid: user.uid,
          email: normalizedEmail,
          displayName: displayName,
          userRole: invited
              ? _roleFromInviteValue(createData['userRole'] as String)
              : UserRole.user,
          mission: createData['mission'] as String?,
          district: createData['district'] as String?,
          region: createData['region'] as String?,
          churchId: createData['churchId'] as String?,
          isApproved: invited,
          approvalStatus: invited ? 'approved' : 'pending',
        );
      }
      return null;
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      rethrow;
    }
  }

  // Get user data from Firestore
  Future<UserModel?> getUserData(String uid) async {
    try {
      DocumentSnapshot doc =
          await _firestore.collection('users').doc(uid).get();

      if (doc.exists) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, uid);
      }
      return null;
    } catch (e) {
      throw 'Failed to fetch user data';
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (e) {
      throw 'Failed to sign out';
    }
  }

  // Reset password
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      throw 'Failed to send password reset email';
    }
  }

  // Update user profile
  Future<void> updateUserProfile({
    required String uid,
    String? displayName,
    bool? isAdmin,
    String? mission,
    String? region,
    String? district,
    String? churchId,
    UserRole? userRole,
    String? roleTitle,
  }) async {
    try {
      Map<String, dynamic> updates = {};
      if (displayName != null) updates['displayName'] = displayName;
      if (isAdmin != null) updates['isAdmin'] = isAdmin;
      if (mission != null) updates['mission'] = mission;
      if (region != null) updates['region'] = region;
      if (district != null) updates['district'] = district;
      if (churchId != null) updates['churchId'] = churchId;
      if (userRole != null) {
        updates['userRole'] = userRole.toString().split('.').last;
      }
      if (roleTitle != null) updates['roleTitle'] = roleTitle;

      if (updates.isNotEmpty) {
        updates['updatedAt'] = FieldValue.serverTimestamp();
        await _firestore.collection('users').doc(uid).update(updates);

        if (displayName != null && currentUser != null) {
          await currentUser!.updateDisplayName(displayName);
        }
      }
    } catch (e) {
      throw 'Failed to update profile: $e';
    }
  }

  // Complete onboarding profile
  Future<void> completeOnboarding({
    required String uid,
    required String missionId,
    String? region,
    String? district,
    String? churchId,
    List<String>? churchIds,
    UserRole? userRole,
    String? roleTitle,
  }) async {
    try {
      Map<String, dynamic> updates = {
        'mission': missionId,
        'onboardingCompleted': true,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Only add region and district if they are provided
      if (region != null) {
        updates['region'] = region;
      }
      if (district != null) {
        updates['district'] = district;
      }

      // Support both single churchId (backward compatibility) and multiple churchIds
      if (churchIds != null && churchIds.isNotEmpty) {
        updates['churchIds'] = churchIds;
        // For backward compatibility, also set churchId to the first one
        updates['churchId'] = churchIds.first;
      } else if (churchId != null) {
        updates['churchId'] = churchId;
        updates['churchIds'] = [churchId];
      }

      if (userRole != null) {
        updates['userRole'] = userRole.toString().split('.').last;
      }
      if (roleTitle != null) updates['roleTitle'] = roleTitle;

      await _firestore.collection('users').doc(uid).update(updates);
    } catch (e) {
      throw 'Failed to complete onboarding: $e';
    }
  }

  // Handle Firebase Auth exceptions
  String _handleAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
        return 'No user found with this email';
      case 'wrong-password':
        return 'Incorrect password';
      case 'email-already-in-use':
        return 'An account already exists with this email';
      case 'invalid-email':
        return 'Invalid email address';
      case 'weak-password':
        return 'Password is too weak';
      case 'user-disabled':
        return 'This account has been disabled';
      case 'too-many-requests':
        return 'Too many failed attempts. Please try again later';
      case 'operation-not-allowed':
        return 'Email/password accounts are not enabled';
      case 'network-request-failed':
        return 'Network error. Please check your connection';
      default:
        return 'Authentication failed: ${e.message}';
    }
  }
}
