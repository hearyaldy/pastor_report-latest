// lib/screens/admin/mission_license_list_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/mission_license_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/utils/theme.dart';

/// Super-Admin-only: view and edit every mission's license record. Phase 1
/// is pure record-keeping — editing this never changes what a mission can
/// actually do in the app.
class MissionLicenseListScreen extends StatefulWidget {
  const MissionLicenseListScreen({super.key});

  @override
  State<MissionLicenseListScreen> createState() => _MissionLicenseListScreenState();
}

class _MissionLicenseListScreenState extends State<MissionLicenseListScreen> {
  List<Mission> _missions = [];
  final Map<String, int> _churchCounts = {};
  bool _isLoadingMissions = true;

  @override
  void initState() {
    super.initState();
    context.read<MissionLicenseProvider>().listenAll();
    _loadMissions();
  }

  Future<void> _loadMissions() async {
    final missions = await MissionService().getAllMissions();
    final counts = await Future.wait(
      missions.map((m) => ChurchService.instance.getChurchesByMission(m.id)),
    );
    if (!mounted) return;
    setState(() {
      _missions = missions;
      for (var i = 0; i < missions.length; i++) {
        _churchCounts[missions[i].id] = counts[i].length;
      }
      _isLoadingMissions = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mission Licenses')),
      body: _isLoadingMissions
          ? const Center(child: CircularProgressIndicator())
          : Consumer<MissionLicenseProvider>(
              builder: (context, licenseProvider, _) {
                final licensesByMission = {
                  for (final l in licenseProvider.allLicenses) l.missionId: l,
                };
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _missions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final mission = _missions[index];
                    final churchCount = _churchCounts[mission.id] ?? 0;
                    final license = licensesByMission[mission.id];
                    return _buildMissionCard(mission, churchCount, license);
                  },
                );
              },
            ),
    );
  }

  Widget _buildMissionCard(Mission mission, int churchCount, MissionLicense? license) {
    return Card(
      child: ListTile(
        title: Text(mission.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          license == null
              ? '$churchCount church(es) · No license record yet'
              : '$churchCount church(es) · ${license.plan.label} · ${license.status.label}'
                  '${license.monthlyAmount > 0 ? ' · RM${license.monthlyAmount.toStringAsFixed(0)}/mo' : ''}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _showEditDialog(mission, churchCount, license),
      ),
    );
  }

  Future<void> _showEditDialog(
      Mission mission, int churchCount, MissionLicense? existing) async {
    final existingLicense = existing ??
        MissionLicense(
          missionId: mission.id,
          churchCountAtBilling: churchCount,
          monthlyAmount: suggestedMonthlyAmount(plan: LicensePlan.standard, churchCount: churchCount),
        );

    var plan = existingLicense.plan;
    var status = existingLicense.status;
    var billingCycle = existingLicense.billingCycle;
    final amountController =
        TextEditingController(text: existingLicense.monthlyAmount.toStringAsFixed(2));
    var startDate = existingLicense.startDate ?? DateTime.now();
    var expiresAt = existingLicense.expiresAt ?? DateTime.now().add(const Duration(days: 30));
    final notesController = TextEditingController(text: existingLicense.notes ?? '');
    final dateFormat = DateFormat('d MMM yyyy');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(mission.name,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                  ],
                ),
                Text('$churchCount church(es) currently',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 16),
                DropdownButtonFormField<LicensePlan>(
                  initialValue: plan,
                  decoration: const InputDecoration(labelText: 'Plan', border: OutlineInputBorder()),
                  items: LicensePlan.values
                      .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                      .toList(),
                  onChanged: (v) => setSheetState(() {
                    plan = v ?? plan;
                    amountController.text =
                        suggestedMonthlyAmount(plan: plan, churchCount: churchCount).toStringAsFixed(2);
                  }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<LicenseStatus>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                  items: LicenseStatus.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) => setSheetState(() => status = v ?? status),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: billingCycle,
                  decoration:
                      const InputDecoration(labelText: 'Billing cycle', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    DropdownMenuItem(value: 'annual', child: Text('Annual')),
                  ],
                  onChanged: (v) => setSheetState(() => billingCycle = v ?? billingCycle),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Monthly amount (RM)',
                    helperText:
                        'Suggested: RM${suggestedMonthlyAmount(plan: plan, churchCount: churchCount).toStringAsFixed(2)} '
                        '(based on $churchCount churches) — override as needed',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _datePickerField(
                        context: context,
                        label: 'Start date',
                        value: startDate,
                        format: dateFormat,
                        onChanged: (d) => setSheetState(() => startDate = d),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _datePickerField(
                        context: context,
                        label: 'Expires on',
                        value: expiresAt,
                        format: dateFormat,
                        onChanged: (d) => setSheetState(() => expiresAt = d),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Notes (optional)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final uid = context.read<AuthProvider>().user?.uid;
                      final updated = existingLicense.copyWith(
                        plan: plan,
                        status: status,
                        billingCycle: billingCycle,
                        churchCountAtBilling: churchCount,
                        monthlyAmount: double.tryParse(amountController.text) ?? 0,
                        startDate: startDate,
                        expiresAt: expiresAt,
                        notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                        updatedBy: uid,
                      );
                      await context.read<MissionLicenseProvider>().upsertLicense(updated);
                      if (context.mounted) Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('SAVE LICENSE'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _datePickerField({
    required BuildContext context,
    required String label,
    required DateTime value,
    required DateFormat format,
    required ValueChanged<DateTime> onChanged,
  }) {
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        child: Text(format.format(value)),
      ),
    );
  }
}
