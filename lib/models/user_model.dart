// lib/models/user_model.dart

enum UserRole {
  user,
  churchTreasurer,
  districtPastor,
  ministerialSecretary,
  officer, // Mission-level officer with read-only access
  director, // Mission-level director with broader access
  editor,
  missionAdmin,
  admin,
  superAdmin,
}

extension UserRoleExtension on UserRole {
  String get displayName {
    switch (this) {
      case UserRole.superAdmin:
        return 'Super Admin';
      case UserRole.admin:
        return 'Admin';
      case UserRole.missionAdmin:
        return 'Mission Admin';
      case UserRole.ministerialSecretary:
        return 'Ministerial Secretary';
      case UserRole.director:
        return 'Director';
      case UserRole.officer:
        return 'Officer';
      case UserRole.editor:
        return 'Editor';
      case UserRole.churchTreasurer:
        return 'Church Treasurer';
      case UserRole.districtPastor:
        return 'District Pastor';
      case UserRole.user:
        return 'User';
    }
  }

  int get level {
    switch (this) {
      case UserRole.superAdmin:
        return 5;
      case UserRole.admin:
        return 4;
      case UserRole.missionAdmin:
        return 3;
      case UserRole.ministerialSecretary:
        return 3; // Same level as mission admin for accessing mission reports
      case UserRole.director:
        return 3; // Mission-level access
      case UserRole.officer:
        return 3; // Mission-level access
      case UserRole.editor:
        return 2;
      case UserRole.churchTreasurer:
        return 1; // Same level as regular user in hierarchy
      case UserRole.districtPastor:
        return 2; // District pastors have higher access than church treasurers
      case UserRole.user:
        return 1;
    }
  }

  bool canManageRole(UserRole targetRole) {
    // SuperAdmin can assign any role
    if (this == UserRole.superAdmin) {
      return true;
    }

    // Admin can only assign missionAdmin, editor, churchTreasurer or user
    if (this == UserRole.admin) {
      return targetRole != UserRole.admin && targetRole != UserRole.superAdmin;
    }

    // MissionAdmin can only assign ministerialSecretary, officer, director, editor, churchTreasurer or user
    if (this == UserRole.missionAdmin) {
      return targetRole == UserRole.ministerialSecretary ||
          targetRole == UserRole.officer ||
          targetRole == UserRole.director ||
          targetRole == UserRole.editor ||
          targetRole == UserRole.churchTreasurer ||
          targetRole == UserRole.user;
    }

    // Other roles cannot assign roles
    return false;
  }
}

class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final UserRole userRole;
  final String? mission;
  final String? district;
  final String? region;
  final String?
      roleTitle; // Stores the specific role title (e.g. District Pastor, Mission Officer)
  final String? churchId; // For church treasurers - assigned church ID
  final bool isPremium;
  final bool onboardingCompleted;
  // False only for a Google sign-in account awaiting admin approval.
  // Absent on legacy/email-password docs, which default to approved.
  final bool isApproved;
  // 'pending' | 'approved' | 'rejected'. Null on legacy/email-password docs.
  final String? approvalStatus;

  UserModel({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.userRole,
    this.mission,
    this.district,
    this.region,
    this.roleTitle,
    this.churchId,
    this.isPremium = false,
    this.onboardingCompleted = false,
    this.isApproved = true,
    this.approvalStatus,
  });

  // Backward compatibility getters
  bool get isAdmin =>
      userRole == UserRole.admin || userRole == UserRole.superAdmin;
  bool get isSuperAdmin => userRole == UserRole.superAdmin;
  bool get isMissionAdmin => userRole == UserRole.missionAdmin;
  bool get isRejected => approvalStatus == 'rejected';
  bool get isMinisterialSecretary => userRole == UserRole.ministerialSecretary;
  bool get isOfficer => userRole == UserRole.officer;
  bool get isDirector => userRole == UserRole.director;
  bool get isEditor => userRole == UserRole.editor;
  bool get isChurchTreasurer => userRole == UserRole.churchTreasurer;
  bool get isPendingApproval => !isApproved;
  bool get canAccessFinancialReports =>
      userRole == UserRole.churchTreasurer ||
      userRole == UserRole.districtPastor ||
      isAdmin ||
      isSuperAdmin;
  bool get canAccessDepartmentReports =>
      userRole == UserRole.districtPastor || isAdmin || isSuperAdmin;
  // Mission-level staff can view all Borang B reports
  bool get canAccessBorangBReports =>
      isMinisterialSecretary || isOfficer || isDirector || isMissionAdmin || isAdmin;
  String? get role => userRole.displayName;

  // Create UserModel from Firebase User and Firestore data
  factory UserModel.fromMap(Map<String, dynamic> map, String uid) {
    // Determine role from map
    UserRole role = UserRole.user;
    final roleTitle = map['roleTitle'] as String?;
    final legacyRole = map['role'] as String?;

    // Check new role field first
    if (map['userRole'] != null) {
      try {
        role = UserRole.values.firstWhere(
          (r) => r.name == map['userRole'],
          orElse: () => UserRole.user,
        );
      } catch (e) {
        role = UserRole.user;
      }
    } else {
      // Backward compatibility with old boolean flags
      if (map['email'] == 'heary@hopetv.asia') {
        role = UserRole.superAdmin;
      } else if (map['isAdmin'] == true) {
        role = UserRole.admin;
      } else if (map['isMissionAdmin'] == true) {
        role = UserRole.missionAdmin;
      } else if (map['isChurchTreasurer'] == true) {
        role = UserRole.churchTreasurer;
      } else if (map['isEditor'] == true) {
        role = UserRole.editor;
      }
    }

    if (role == UserRole.user) {
      if (roleTitle == 'Church Treasurer' ||
          roleTitle == 'Church Treasure' ||
          legacyRole == 'Church Treasurer' ||
          legacyRole == 'Church Treasure') {
        role = UserRole.churchTreasurer;
      } else if (roleTitle == 'District Pastor' ||
          roleTitle == 'Pastor' ||
          legacyRole == 'District Pastor') {
        // 'Pastor' was the legacy label for districtPastor before v3.0.8
        role = UserRole.districtPastor;
      } else if (roleTitle == 'Mission Admin' ||
          legacyRole == 'Mission Admin') {
        role = UserRole.missionAdmin;
      } else if (roleTitle == 'Ministerial Secretary' ||
          legacyRole == 'Ministerial Secretary') {
        role = UserRole.ministerialSecretary;
      } else if (roleTitle == 'Mission Officer' ||
          roleTitle == 'Officer' ||
          legacyRole == 'Officer') {
        role = UserRole.officer;
      } else if (roleTitle == 'Mission Director' ||
          roleTitle == 'Director' ||
          legacyRole == 'Director') {
        role = UserRole.director;
      }
    }

    return UserModel(
      uid: uid,
      email: map['email'] ?? '',
      displayName: map['displayName'] ?? '',
      userRole: role,
      mission: map['mission'],
      district: map['district'],
      region: map['region'],
      roleTitle: map['roleTitle'],
      churchId: map['churchId'],
      isPremium: map['isPremium'] ?? false,
      onboardingCompleted: map['onboardingCompleted'] ?? false,
      isApproved: map['isApproved'] ?? true,
      approvalStatus: map['approvalStatus'],
    );
  }

  // Convert UserModel to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'displayName': displayName,
      'userRole': userRole.name,
      // Keep backward compatibility
      'isAdmin': isAdmin,
      'isEditor': isEditor,
      'isMissionAdmin': isMissionAdmin,
      'mission': mission,
      'district': district,
      'region': region,
      'roleTitle': roleTitle,
      'churchId': churchId,
      'role': role,
      'isPremium': isPremium,
      'onboardingCompleted': onboardingCompleted,
    };
  }

  // Get user role as string
  String get roleString => userRole.displayName;

  // Display role: falls back to roleTitle when userRole is still the generic
  // 'user' value (e.g. onboarding write was blocked before the rule fix).
  String get displayRole =>
      userRole == UserRole.user && roleTitle != null ? roleTitle! : roleString;

  // Permission checks
  bool canManageUsers() => userRole.level >= UserRole.admin.level;
  bool canManageMissions() => userRole.level >= UserRole.admin.level;
  bool canManageDepartments() =>
      userRole.level >= UserRole.missionAdmin.level &&
      userRole != UserRole.districtPastor;
  bool canEditDepartmentUrls() =>
      userRole.level >= UserRole.editor.level &&
      userRole != UserRole.districtPastor;
  // Matches the firestore.rules `isEditorInMission()` helper exactly: Admin/
  // SuperAdmin everywhere, Mission Admin or Editor within their own mission.
  bool canManageResources() =>
      userRole.level >= UserRole.admin.level ||
      userRole == UserRole.missionAdmin ||
      userRole == UserRole.editor;
  bool canCreateSuperAdmin() => userRole == UserRole.superAdmin;
  bool canAssignRole(UserRole targetRole) => userRole.canManageRole(targetRole);

  // Mission-specific permissions
  bool canManageMission(String? missionName) {
    if (userRole.level >= UserRole.admin.level) {
      return true; // Admin can manage all
    }
    if (userRole == UserRole.missionAdmin) return mission == missionName;
    return false;
  }

  UserModel copyWith({
    String? uid,
    String? email,
    String? displayName,
    UserRole? userRole,
    String? mission,
    String? district,
    String? region,
    String? roleTitle,
    String? churchId,
    bool? isPremium,
    bool? onboardingCompleted,
    bool? isApproved,
    String? approvalStatus,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      userRole: userRole ?? this.userRole,
      mission: mission ?? this.mission,
      district: district ?? this.district,
      region: region ?? this.region,
      roleTitle: roleTitle ?? this.roleTitle,
      churchId: churchId ?? this.churchId,
      isPremium: isPremium ?? this.isPremium,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      isApproved: isApproved ?? this.isApproved,
      approvalStatus: approvalStatus ?? this.approvalStatus,
    );
  }
}
