import 'package:flutter/material.dart';
import 'package:pastor_report/models/district_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/services/district_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/user_management_service.dart';

/// Full-page review of Google sign-in accounts awaiting admin approval —
/// styled like the rest of the app's list screens (shadowed cards, rounded
/// 16 corners) instead of the AlertDialog this replaced.
///
/// A global admin/super admin sees every pending sign-in. A mission admin
/// sees unclaimed sign-ins (no mission yet) from any mission — which they
/// may claim into their own mission as part of approving — plus any
/// already tagged to their own mission. Approving is also where the
/// mission (and optionally district/region) gets assigned, since these
/// accounts skip Mission Selection and Onboarding entirely.
class PendingAccountApprovalsScreen extends StatelessWidget {
  final UserModel adminUser;

  const PendingAccountApprovalsScreen({super.key, required this.adminUser});

  bool get _isGlobalAdmin => adminUser.isAdmin;

  BoxDecoration _cardDecoration(BuildContext context) {
    return BoxDecoration(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Theme.of(context).shadowColor.withValues(alpha: 0.05),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  Future<void> _approve(BuildContext context, UserModel user) async {
    final assignment = await showDialog<_MissionAssignment>(
      context: context,
      builder: (_) => _ApproveDialog(
        targetUser: user,
        isGlobalAdmin: _isGlobalAdmin,
        callerMissionId: adminUser.mission ?? '',
        adminRole: adminUser.userRole,
      ),
    );
    if (assignment == null) return;

    try {
      await UserManagementService().approveUser(
        uid: user.uid,
        approvedByUid: adminUser.uid,
        missionId: assignment.missionId,
        districtId: assignment.districtId,
        regionId: assignment.regionId,
        userRole: assignment.userRole,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${user.displayName} approved.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _reject(BuildContext context, UserModel user) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Reject Account'),
            content: Text(
              'Reject ${user.displayName} (${user.email})? They will see this '
              'as not approved and can contact their Mission Admin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('REJECT'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    try {
      await UserManagementService()
          .rejectUser(uid: user.uid, rejectedByUid: adminUser.uid);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${user.displayName} rejected.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _accountCard(BuildContext context, UserModel user) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.teal.withValues(alpha: 0.1),
                child: Icon(Icons.person, color: Colors.teal.shade700),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.displayName,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _approve(context, user),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('APPROVE'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.green.shade700,
                    side: BorderSide(color: Colors.green.shade300),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _reject(context, user),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('REJECT'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade400,
                    side: BorderSide(color: Colors.red.shade300),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.person_add_alt_1_outlined,
              size: 64, color: Theme.of(context).dividerColor),
          const SizedBox(height: 16),
          Text(
            'No pending accounts',
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState(BuildContext context, Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'Could not load pending accounts',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '$error',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _streamList(
      BuildContext context, AsyncSnapshot<List<UserModel>> snapshot) {
    if (snapshot.hasError) return _errorState(context, snapshot.error!);
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    final pending = snapshot.data ?? [];
    if (pending.isEmpty) return _emptyState(context);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: pending.length,
      itemBuilder: (context, index) => _accountCard(context, pending[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = UserManagementService();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Pending Account Approvals')),
      body: _isGlobalAdmin
          ? StreamBuilder<List<UserModel>>(
              stream: service.streamAllPendingApproval(),
              builder: (context, snapshot) => _streamList(context, snapshot),
            )
          : DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  const TabBar(
                    tabs: [
                      Tab(text: 'New Sign-ups'),
                      Tab(text: 'In Your Mission'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        StreamBuilder<List<UserModel>>(
                          stream: service.streamUnclaimedPendingApproval(),
                          builder: (context, snapshot) =>
                              _streamList(context, snapshot),
                        ),
                        StreamBuilder<List<UserModel>>(
                          stream: service.streamPendingApprovalForMission(
                              adminUser.mission ?? ''),
                          builder: (context, snapshot) =>
                              _streamList(context, snapshot),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _MissionAssignment {
  final String missionId;
  final String? districtId;
  final String? regionId;
  final UserRole userRole;

  _MissionAssignment({
    required this.missionId,
    this.districtId,
    this.regionId,
    required this.userRole,
  });
}

/// Collects the mission (and optionally district) and role to assign while
/// approving. A mission admin's mission is fixed to their own; a global
/// admin/super admin picks from every mission. The role options are
/// whatever the approving admin is allowed to assign (same hierarchy as
/// the User Management "Change Role" action).
class _ApproveDialog extends StatefulWidget {
  final UserModel targetUser;
  final bool isGlobalAdmin;
  final String callerMissionId;
  final UserRole adminRole;

  const _ApproveDialog({
    required this.targetUser,
    required this.isGlobalAdmin,
    required this.callerMissionId,
    required this.adminRole,
  });

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final MissionService _missionService = MissionService();
  final DistrictService _districtService = DistrictService.instance;

  List<Mission> _missions = [];
  List<District> _districts = [];
  String? _selectedMissionId;
  String? _selectedDistrictId;
  late UserRole _selectedRole;
  late List<UserRole> _availableRoles;
  bool _loadingMissions = true;
  bool _loadingDistricts = false;

  @override
  void initState() {
    super.initState();
    _availableRoles = UserRole.values
        .where((r) => widget.adminRole.canManageRole(r))
        .toList();
    _selectedRole =
        _availableRoles.contains(UserRole.user) ? UserRole.user : _availableRoles.first;
    if (widget.isGlobalAdmin) {
      _loadMissions();
    } else {
      _selectedMissionId = widget.callerMissionId;
      _loadingMissions = false;
      _loadDistricts(widget.callerMissionId);
    }
  }

  Future<void> _loadMissions() async {
    try {
      final missions = await _missionService.getAllMissions();
      if (!mounted) return;
      setState(() {
        _missions = missions;
        _loadingMissions = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMissions = false);
    }
  }

  Future<void> _loadDistricts(String missionId) async {
    setState(() {
      _loadingDistricts = true;
      _districts = [];
      _selectedDistrictId = null;
    });
    try {
      final districts = await _districtService.getDistrictsByMission(missionId);
      if (!mounted) return;
      setState(() {
        _districts = districts;
        _loadingDistricts = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingDistricts = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Approve ${widget.targetUser.displayName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Assign a mission (and optionally a district) to activate this account. '
              'It skips onboarding and goes straight to the dashboard.',
            ),
            const SizedBox(height: 16),
            if (widget.isGlobalAdmin) ...[
              _loadingMissions
                  ? const Center(child: CircularProgressIndicator())
                  : DropdownButtonFormField<String>(
                      initialValue: _selectedMissionId,
                      decoration: const InputDecoration(labelText: 'Mission'),
                      items: _missions
                          .map((m) =>
                              DropdownMenuItem(value: m.id, child: Text(m.name)))
                          .toList(),
                      onChanged: (value) {
                        setState(() => _selectedMissionId = value);
                        if (value != null) _loadDistricts(value);
                      },
                    ),
              const SizedBox(height: 12),
            ],
            if (_selectedMissionId != null)
              _loadingDistricts
                  ? const Center(child: CircularProgressIndicator())
                  : DropdownButtonFormField<String>(
                      initialValue: _selectedDistrictId,
                      decoration:
                          const InputDecoration(labelText: 'District (optional)'),
                      items: _districts
                          .map((d) =>
                              DropdownMenuItem(value: d.id, child: Text(d.name)))
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _selectedDistrictId = value),
                    ),
            const SizedBox(height: 12),
            DropdownButtonFormField<UserRole>(
              initialValue: _selectedRole,
              decoration: const InputDecoration(labelText: 'Role'),
              items: _availableRoles
                  .map((r) =>
                      DropdownMenuItem(value: r, child: Text(r.displayName)))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _selectedRole = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: _selectedMissionId == null
              ? null
              : () {
                  String? regionId;
                  if (_selectedDistrictId != null) {
                    for (final d in _districts) {
                      if (d.id == _selectedDistrictId) {
                        regionId = d.regionId;
                        break;
                      }
                    }
                  }
                  Navigator.pop(
                    context,
                    _MissionAssignment(
                      missionId: _selectedMissionId!,
                      districtId: _selectedDistrictId,
                      regionId: regionId,
                      userRole: _selectedRole,
                    ),
                  );
                },
          child: const Text('APPROVE'),
        ),
      ],
    );
  }
}
