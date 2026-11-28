// lib/screens/mission_selection_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/utils/theme.dart';

/// Shown once for a first-time Google sign-in account, before onboarding,
/// since onboarding requires a mission to already be set on the user's
/// profile (email/password signups set it earlier, during registration).
class MissionSelectionScreen extends StatefulWidget {
  const MissionSelectionScreen({super.key});

  @override
  State<MissionSelectionScreen> createState() =>
      _MissionSelectionScreenState();
}

class _MissionSelectionScreenState extends State<MissionSelectionScreen> {
  final MissionService _missionService = MissionService();
  List<Mission> _missions = [];
  String? _selectedMissionId;
  bool _isLoading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadMissions();
  }

  Future<void> _loadMissions() async {
    try {
      final missions = await _missionService.getAllMissions();
      if (!mounted) return;
      setState(() {
        _missions = missions;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load missions: $e')),
      );
    }
  }

  Future<void> _continue() async {
    if (_selectedMissionId == null) return;

    setState(() => _isSubmitting = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;

    try {
      if (user != null) {
        await authProvider.updateMission(_selectedMissionId!);
      }
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, AppConstants.routeOnboarding);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save mission: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Select Your Mission')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Which mission are you with?',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'This determines which churches, districts, and reports you can see.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    Expanded(
                      child: ListView.separated(
                        itemCount: _missions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final mission = _missions[index];
                          final selected = mission.id == _selectedMissionId;
                          return Card(
                            elevation: selected ? 2 : 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: selected
                                    ? AppTheme.primary
                                    : theme.dividerColor,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: RadioListTile<String>(
                              title: Text(mission.name),
                              subtitle:
                                  mission.code != null ? Text(mission.code!) : null,
                              value: mission.id,
                              groupValue: _selectedMissionId,
                              onChanged: (value) {
                                setState(() => _selectedMissionId = value);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: (_selectedMissionId == null || _isSubmitting)
                            ? null
                            : _continue,
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Text('Continue', style: TextStyle(fontSize: 18)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
