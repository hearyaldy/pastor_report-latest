// lib/screens/mission_selection_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/widgets/auth/auth_flow_layout.dart';

/// Shown once for a first-time Google sign-in account, right after the
/// pending account is created and before it reaches the awaiting-approval
/// screen. Without this, the account's `mission` field stays empty, and
/// every Mission Admin across every mission sees it in their approvals
/// queue as an unclaimed sign-in; picking a mission here scopes it to that
/// mission's own Mission Admin instead. Firestore rules allow this one
/// self-update (mission/district/region/churchId) while the account is
/// still a freshly-created, not-yet-approved 'user' — see canUpdateUser.
class MissionSelectionScreen extends StatefulWidget {
  const MissionSelectionScreen({super.key});

  @override
  State<MissionSelectionScreen> createState() => _MissionSelectionScreenState();
}

class _MissionSelectionScreenState extends State<MissionSelectionScreen> {
  final MissionService _missionService = MissionService();
  List<Mission> _missions = [];
  String? _selectedMissionId;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String _query = '';
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _loadMissions();
  }

  Future<void> _loadMissions() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      final missions = await _missionService.getAllMissions();
      if (!mounted) return;
      setState(() {
        _missions = missions..sort((a, b) => a.name.compareTo(b.name));
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _continue() async {
    if (_selectedMissionId == null || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;

    try {
      if (user != null) {
        await authProvider.updateMission(_selectedMissionId!);
      }
      if (!mounted) return;
      // The account is still pending — this lands on Home, where
      // MainScreen shows the awaiting-approval notice until a Mission
      // Admin for the chosen mission reviews it.
      Navigator.pushReplacementNamed(context, AppConstants.routeHome);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save mission: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filtered = _missions
        .where(
          (mission) => '${mission.name} ${mission.code ?? ''}'
              .toLowerCase()
              .contains(_query.toLowerCase()),
        )
        .toList();
    final selection = _missions.where((m) => m.id == _selectedMissionId);

    return AuthFlowLayout(
      showCard: false,
      title: 'Find your mission',
      subtitle:
          'Choose the mission you serve with. We’ll send your account '
          'request to its Mission Admin for review.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading missions…'),
                ],
              ),
            )
          else if (_loadFailed || _missions.isEmpty)
            AuthInfoBox(
              showBackground: false,
              icon: Icons.cloud_off_outlined,
              message: _loadFailed
                  ? 'We couldn’t load the missions. Please try again.'
                  : 'No missions are available yet. Please contact your Mission Admin.',
            )
          else ...[
            TextField(
              enabled: !_isSubmitting,
              onChanged: (value) => setState(() => _query = value.trim()),
              decoration: const InputDecoration(
                filled: false,
                hintText: 'Search missions',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${filtered.length} ${filtered.length == 1 ? 'mission' : 'missions'}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No missions match your search. Try a different name.',
                  textAlign: TextAlign.center,
                ),
              ),
            // One scroll surface keeps the list accessible on small screens
            // and when the keyboard or larger system text reduces the viewport.
            ...filtered.map((mission) {
              final selected = mission.id == _selectedMissionId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  selected: selected,
                  button: true,
                  child: Material(
                    color: selected
                        ? colors.primary.withAlpha(15)
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: selected
                            ? colors.primary
                            : colors.outlineVariant,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _isSubmitting
                          ? null
                          : () =>
                                setState(() => _selectedMissionId = mission.id),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.church_outlined,
                                color: colors.primary,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mission.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (mission.code?.isNotEmpty == true) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      mission.code!,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: selected ? colors.primary : colors.outline,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 16),
          if (selection.isNotEmpty) ...[
            Text(
              'Selected: ${selection.first.name}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
          ],
          if (_loadFailed || (!_isLoading && _missions.isEmpty))
            OutlinedButton.icon(
              onPressed: _loadMissions,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reload missions'),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: FilledButton(
                onPressed: (_selectedMissionId == null || _isSubmitting)
                    ? null
                    : _continue,
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Continue to approval'),
              ),
            ),
          const SizedBox(height: 20),
          const AuthInfoBox(
            showBackground: false,
            icon: Icons.admin_panel_settings_outlined,
            message:
                'Your Mission Admin will confirm your access before '
                'you can view reports and mission data.',
          ),
        ],
      ),
    );
  }
}
