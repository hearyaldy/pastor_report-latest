import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
// lib/screens/admin/mission_license_list_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/mission_license_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';
import 'package:pastor_report/screens/department_reports/department_report_pdf_preview_screen.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/mission_license_invoice_service.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

/// Super-Admin-only: view and edit every mission's license record. Phase 1
/// is pure record-keeping — editing this never changes what a mission can
/// actually do in the app.
class MissionLicenseListScreen extends StatefulWidget {
  const MissionLicenseListScreen({super.key});

  @override
  State<MissionLicenseListScreen> createState() =>
      _MissionLicenseListScreenState();
}

class _MissionLicenseListScreenState extends State<MissionLicenseListScreen> {
  List<Mission> _missions = [];
  final Map<String, int> _churchCounts = {};
  bool _isLoadingMissions = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    context.read<MissionLicenseProvider>().listenAll();
    _loadMissions();
  }

  Future<void> _loadMissions() async {
    setState(() {
      _isLoadingMissions = true;
      _loadError = null;
    });
    try {
      final missions = await MissionService().getAllMissions();
      final counts = await Future.wait(
        missions.map(
          (m) => ChurchService.instance.getChurchesByMissionId(m.id),
        ),
      );
      if (!mounted) return;
      setState(() {
        _missions = missions;
        for (var i = 0; i < missions.length; i++) {
          _churchCounts[missions[i].id] = counts[i].length;
        }
        _isLoadingMissions = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load missions: $e';
        _isLoadingMissions = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: WebWrapper(
        child: RefreshIndicator(
          onRefresh: _loadMissions,
          child: CustomScrollView(
            slivers: [
              _buildAppBar(),
              if (_isLoadingMissions)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_loadError != null)
                SliverFillRemaining(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _loadMissions,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                _buildStatsRow(),
                _buildMissionsList(),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SliverAppBar(
      expandedHeight: 140,
      pinned: true,
      elevation: 0,
      backgroundColor: colorScheme.primary,
      foregroundColor: Colors.white,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colorScheme.primary,
                colorScheme.primary.withValues(alpha: 0.9),
                colorScheme.primaryContainer,
              ],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 50),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.verified_outlined,
                      size: 28,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mission Licenses',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Track plan, status, and billing per mission',
                          style: TextStyle(fontSize: 14, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _loadMissions,
        ),
      ],
    );
  }

  Widget _buildStatsRow() {
    return SliverToBoxAdapter(
      child: Consumer<MissionLicenseProvider>(
        builder: (context, licenseProvider, _) {
          final licensesByMission = {
            for (final l in licenseProvider.allLicenses) l.missionId: l,
          };
          final licensedCount = _missions
              .where((m) => licensesByMission[m.id] != null)
              .length;
          // monthlyAmount holds whatever's charged per its own billing
          // cycle, so annual licenses need dividing by 12 to combine with
          // monthly ones into a single "projected per month" figure.
          final projectedMonthly = licenseProvider.allLicenses
              .where(
                (l) =>
                    l.status == LicenseStatus.active ||
                    l.status == LicenseStatus.trial,
              )
              .fold<double>(
                0,
                (sum, l) =>
                    sum +
                    (l.billingCycle == 'annual'
                        ? l.monthlyAmount / 12
                        : l.monthlyAmount),
              );

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: ResponsiveCardGrid(
              minCardWidth: 130,
              maxColumns: 3,
              children: [
                _buildStatCard(
                  'Missions',
                  '${_missions.length}',
                  Icons.public,
                  Colors.blue,
                ),
                _buildStatCard(
                  'Licensed',
                  '$licensedCount',
                  Icons.verified,
                  Colors.green,
                ),
                _buildStatCard(
                  'Monthly',
                  'RM${projectedMonthly.toStringAsFixed(0)}',
                  Icons.payments_outlined,
                  Colors.indigo,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) => StatisticCard(
    label: title,
    value: value,
    icon: icon,
    accent: color,
    valueFontSize: 32,
  );

  Widget _buildMissionsList() {
    return SliverToBoxAdapter(
      child: Consumer<MissionLicenseProvider>(
        builder: (context, licenseProvider, _) {
          final licensesByMission = {
            for (final l in licenseProvider.allLicenses) l.missionId: l,
          };
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: _missions.map((mission) {
                final churchCount = _churchCounts[mission.id] ?? 0;
                final license = licensesByMission[mission.id];
                return _buildMissionCard(mission, churchCount, license);
              }).toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMissionCard(
    Mission mission,
    int churchCount,
    MissionLicense? license,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColor = license == null
        ? colorScheme.onSurfaceVariant
        : (license.status == LicenseStatus.active ||
              license.status == LicenseStatus.trial)
        ? Colors.green.shade700
        : Colors.red.shade700;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showEditDialog(mission, churchCount, license),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    license == null
                        ? Icons.help_outline
                        : (license.status == LicenseStatus.active ||
                              license.status == LicenseStatus.trial)
                        ? Icons.verified
                        : Icons.error_outline,
                    color: statusColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mission.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$churchCount church(es)',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (license == null)
                        Text(
                          'No license record yet',
                          style: TextStyle(
                            fontSize: 13,
                            color: statusColor,
                            fontWeight: FontWeight.w500,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            _buildBadge(
                              license.plan.label,
                              colorScheme.primary,
                            ),
                            _buildBadge(license.status.label, statusColor),
                            if (license.monthlyAmount > 0)
                              _buildBadge(
                                'RM${license.monthlyAmount.toStringAsFixed(0)}/${license.billingCycle == 'annual' ? 'yr' : 'mo'}',
                                Colors.indigo,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (license != null)
                  IconButton(
                    icon: const Icon(Icons.receipt_long_outlined),
                    tooltip: 'Generate invoice',
                    onPressed: () => _generateInvoice(mission, license),
                  ),
                Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _generateInvoice(Mission mission, MissionLicense license) {
    if (license.billingEmail != null && license.billingEmail!.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Address the email to: ${license.billingEmail}'),
        ),
      );
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DepartmentReportPdfPreviewScreen(
          title: 'Invoice — ${mission.name}',
          fileName:
              '${MissionLicenseInvoiceService.instance.invoiceNumberFor(license, DateTime.now())}.pdf',
          buildPdf: (_) => MissionLicenseInvoiceService.instance
              .buildInvoicePdfBytes(mission: mission, license: license),
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Future<void> _showEditDialog(
    Mission mission,
    int churchCount,
    MissionLicense? existing,
  ) async {
    final existingLicense =
        existing ??
        MissionLicense(
          missionId: mission.id,
          churchCountAtBilling: churchCount,
          monthlyAmount: suggestedMonthlyAmount(
            plan: LicensePlan.standard,
            churchCount: churchCount,
          ),
          setupFee: suggestedSetupFee(churchCount: churchCount),
        );

    var plan = existingLicense.plan;
    var status = existingLicense.status;
    var billingCycle = existingLicense.billingCycle;
    final amountController = TextEditingController(
      text: existingLicense.monthlyAmount.toStringAsFixed(2),
    );
    final setupFeeController = TextEditingController(
      text: existingLicense.setupFee.toStringAsFixed(2),
    );
    var setupFeePaid = existingLicense.setupFeePaid;
    var startDate = existingLicense.startDate ?? DateTime.now();
    var expiresAt =
        existingLicense.expiresAt ??
        DateTime.now().add(const Duration(days: 30));
    final notesController = TextEditingController(
      text: existingLicense.notes ?? '',
    );
    final billingEmailController = TextEditingController(
      text: existingLicense.billingEmail ?? '',
    );
    final dateFormat = DateFormat('d MMM yyyy');
    var isSaving = false;
    // New records default to the formula; editing an existing one starts in
    // manual mode so opening the sheet never silently overwrites a value
    // someone deliberately customized.
    var isAutoCalc = existing == null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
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
                    Text(
                      mission.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Text(
                  '$churchCount church(es) currently',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<LicensePlan>(
                  initialValue: plan,
                  decoration: const InputDecoration(
                    labelText: 'Plan',
                    border: OutlineInputBorder(),
                  ),
                  items: LicensePlan.values
                      .map(
                        (p) => DropdownMenuItem(value: p, child: Text(p.label)),
                      )
                      .toList(),
                  onChanged: (v) => setSheetState(() {
                    plan = v ?? plan;
                    if (isAutoCalc) {
                      amountController.text =
                          (billingCycle == 'annual'
                                  ? suggestedAnnualAmount(
                                      plan: plan,
                                      churchCount: churchCount,
                                    )
                                  : suggestedMonthlyAmount(
                                      plan: plan,
                                      churchCount: churchCount,
                                    ))
                              .toStringAsFixed(2);
                    }
                  }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<LicenseStatus>(
                  initialValue: status,
                  decoration: const InputDecoration(
                    labelText: 'Status',
                    border: OutlineInputBorder(),
                  ),
                  items: LicenseStatus.values
                      .map(
                        (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                      )
                      .toList(),
                  onChanged: (v) => setSheetState(() => status = v ?? status),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: billingCycle,
                  decoration: const InputDecoration(
                    labelText: 'Billing cycle',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    DropdownMenuItem(value: 'annual', child: Text('Annual')),
                  ],
                  onChanged: (v) => setSheetState(() {
                    final newCycle = v ?? billingCycle;
                    if (newCycle == billingCycle) return;
                    // The amount field's meaning switches between "per
                    // month" and "per year" with the cycle. In auto-calc
                    // mode, recompute from the formula; otherwise convert
                    // whatever manual figure is already there, so picking
                    // Annual never just relabels the old monthly number.
                    if (isAutoCalc) {
                      amountController.text =
                          (newCycle == 'annual'
                                  ? suggestedAnnualAmount(
                                      plan: plan,
                                      churchCount: churchCount,
                                    )
                                  : suggestedMonthlyAmount(
                                      plan: plan,
                                      churchCount: churchCount,
                                    ))
                              .toStringAsFixed(2);
                    } else {
                      final current =
                          double.tryParse(amountController.text) ?? 0;
                      if (current > 0) {
                        final converted = newCycle == 'annual'
                            ? current * 12 * 0.85
                            : current / (12 * 0.85);
                        amountController.text = converted.toStringAsFixed(2);
                      }
                    }
                    billingCycle = newCycle;
                    // The expiry term tracks the billing cycle too — a
                    // monthly plan runs a month, an annual plan runs a
                    // year, both counted from the start date.
                    expiresAt = _addCycleDuration(startDate, billingCycle);
                  }),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-calculate from church count'),
                  subtitle: Text(
                    isAutoCalc
                        ? 'Amount and setup fee are computed from the $churchCount churches below'
                        : 'Editing manually — toggle on to use the formula instead',
                  ),
                  value: isAutoCalc,
                  onChanged: (v) => setSheetState(() {
                    isAutoCalc = v;
                    if (isAutoCalc) {
                      amountController.text =
                          (billingCycle == 'annual'
                                  ? suggestedAnnualAmount(
                                      plan: plan,
                                      churchCount: churchCount,
                                    )
                                  : suggestedMonthlyAmount(
                                      plan: plan,
                                      churchCount: churchCount,
                                    ))
                              .toStringAsFixed(2);
                      setupFeeController.text = suggestedSetupFee(
                        churchCount: churchCount,
                      ).toStringAsFixed(2);
                    }
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountController,
                  enabled: !isAutoCalc,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: billingCycle == 'annual'
                        ? 'Annual amount (RM)'
                        : 'Monthly amount (RM)',
                    helperText: isAutoCalc
                        ? 'From formula ($churchCount churches, ~15% off for annual)'
                        : billingCycle == 'annual'
                        ? 'Suggested: RM${suggestedAnnualAmount(plan: plan, churchCount: churchCount).toStringAsFixed(2)} — manual override'
                        : 'Suggested: RM${suggestedMonthlyAmount(plan: plan, churchCount: churchCount).toStringAsFixed(2)} — manual override',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: setupFeeController,
                  enabled: !isAutoCalc,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'One-time setup fee (RM)',
                    helperText: isAutoCalc
                        ? 'From formula: RM${suggestedSetupFee(churchCount: churchCount).toStringAsFixed(2)} (data import, admin setup, training)'
                        : 'Suggested: RM${suggestedSetupFee(churchCount: churchCount).toStringAsFixed(2)} — manual override',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: billingEmailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Billing contact email (optional)',
                    helperText:
                        'Shown as a reminder when you generate an invoice for this mission',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Setup fee paid'),
                  value: setupFeePaid,
                  onChanged: (v) => setSheetState(() => setupFeePaid = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _datePickerField(
                        context: context,
                        label: 'Start date',
                        value: startDate,
                        format: dateFormat,
                        onChanged: (d) => setSheetState(() {
                          startDate = d;
                          // Moving the start date shifts the expiry by the
                          // same one-cycle term rather than leaving a stale
                          // expiry behind.
                          expiresAt = _addCycleDuration(
                            startDate,
                            billingCycle,
                          );
                        }),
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
                    labelText: 'Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            setSheetState(() => isSaving = true);
                            final uid = context.read<AuthProvider>().user?.uid;
                            final updated = existingLicense.copyWith(
                              plan: plan,
                              status: status,
                              billingCycle: billingCycle,
                              churchCountAtBilling: churchCount,
                              monthlyAmount:
                                  double.tryParse(amountController.text) ?? 0,
                              setupFee:
                                  double.tryParse(setupFeeController.text) ?? 0,
                              setupFeePaid: setupFeePaid,
                              billingEmail:
                                  billingEmailController.text.trim().isEmpty
                                  ? null
                                  : billingEmailController.text.trim(),
                              startDate: startDate,
                              expiresAt: expiresAt,
                              notes: notesController.text.trim().isEmpty
                                  ? null
                                  : notesController.text.trim(),
                              updatedBy: uid,
                            );
                            try {
                              await context
                                  .read<MissionLicenseProvider>()
                                  .upsertLicense(updated);
                              if (context.mounted) Navigator.pop(context);
                            } catch (e) {
                              if (context.mounted) {
                                setSheetState(() => isSaving = false);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to save license: $e'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : const Text('SAVE LICENSE'),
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

  /// One billing cycle's worth of time added to [start] — a calendar month
  /// for 'monthly', a calendar year for 'annual' — clamping to the target
  /// month's last day so e.g. 31 Jan + 1 month lands on 28/29 Feb instead
  /// of overflowing into March.
  DateTime _addCycleDuration(DateTime start, String cycle) {
    if (cycle == 'annual') {
      return DateTime(start.year + 1, start.month, start.day);
    }
    final nextMonth = start.month == 12 ? 1 : start.month + 1;
    final nextYear = start.month == 12 ? start.year + 1 : start.year;
    final lastDayOfNextMonth = DateTime(nextYear, nextMonth + 1, 0).day;
    return DateTime(
      nextYear,
      nextMonth,
      start.day > lastDayOfNextMonth ? lastDayOfNextMonth : start.day,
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
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        child: Text(format.format(value)),
      ),
    );
  }
}
