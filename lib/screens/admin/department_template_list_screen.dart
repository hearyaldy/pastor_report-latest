import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
// lib/screens/admin/department_template_list_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/department_report_template_provider.dart';
import 'package:pastor_report/screens/admin/department_template_editor_screen.dart';
import 'package:pastor_report/screens/department_reports/department_summary_screen.dart';
import 'package:pastor_report/utils/license_gate.dart';
import 'package:pastor_report/utils/theme_colors.dart';

/// Admin screen for managing department report templates — the data that
/// drives both the District Pastor's dynamic filler and its consolidated
/// summary. Adding/editing a department here takes effect immediately for
/// every user, no app rebuild needed.
class DepartmentTemplateListScreen extends StatefulWidget {
  const DepartmentTemplateListScreen({super.key});

  @override
  State<DepartmentTemplateListScreen> createState() =>
      _DepartmentTemplateListScreenState();
}

class _DepartmentTemplateListScreenState
    extends State<DepartmentTemplateListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DepartmentReportTemplateProvider>().listenAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    // A Mission Admin reaches this screen too (Premium, for their own
    // mission's custom departments) — but only Admin/Super Admin manage the
    // shared global defaults (seeding, editing, deleting them).
    final isGlobalAdmin = user?.canManageMissions() ?? false;

    return Scaffold(
      body: Consumer<DepartmentReportTemplateProvider>(
        builder: (context, provider, _) {
          final isLoading = provider.isLoading && provider.allTemplates.isEmpty;
          final templates = isGlobalAdmin
              ? provider.allTemplates
              : provider.allTemplates
                    .where(
                      (t) =>
                          t.missionId == null || t.missionId == user?.mission,
                    )
                    .toList();

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _buildModernAppBar(isGlobalAdmin),
              if (isLoading)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (templates.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fact_check_outlined,
                            size: 80,
                            color: context.colors.emptyStateIcon,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'No department reports defined yet.',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (isGlobalAdmin) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _seedDefaults,
                              child: const Text('Seed default departments'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _buildInfographics(templates),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildCard(
                          templates[index],
                          isGlobalAdmin ||
                              templates[index].missionId == user?.mission,
                        ),
                      ),
                      childCount: templates.length,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddTemplateDialog(isGlobalAdmin, user),
        backgroundColor: context.colors.primary,
        foregroundColor: context.colors.onPrimary,
        icon: const Icon(Icons.add),
        label: const Text('Add Department'),
      ),
    );
  }

  Widget _buildModernAppBar(bool isGlobalAdmin) {
    return SliverAppBar(
      expandedHeight: 120,
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: context.colors.primary,
      actions: [
        if (isGlobalAdmin)
          IconButton(
            icon: const Icon(Icons.auto_fix_high),
            tooltip:
                'Seed default departments (Kanak-Kanak, Penatalayanan, SSPM, Wanita)',
            onPressed: _seedDefaults,
          ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.colors.primary,
                context.colors.withAlpha(context.colors.primary, 0.8),
                context.colors.primaryContainer,
              ],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(56, 20, 56, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Department Report Management',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: context.colors.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Configure quarterly report fields',
                    style: TextStyle(
                      fontSize: 14,
                      color: context.colors.withAlpha(
                        context.colors.onPrimary,
                        0.9,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        titlePadding: const EdgeInsets.only(left: 56, bottom: 16),
      ),
    );
  }

  Widget _buildInfographics(List<DepartmentReportTemplate> templates) {
    final activeCount = templates.where((t) => t.isActive).length;
    final customCount = templates.where((t) => t.missionId != null).length;

    return ResponsiveCardGrid(
      minCardWidth: 130,
      maxColumns: 3,
      children: [
        _buildStatCard(
          'Departments',
          '${templates.length}',
          Icons.fact_check,
          context.colors.primary,
        ),
        _buildStatCard(
          'Active',
          '$activeCount',
          Icons.check_circle,
          Colors.green,
        ),
        _buildStatCard('Custom', '$customCount', Icons.star, Colors.amber),
      ],
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
  ) => StatisticCard(
    label: label,
    value: value,
    icon: icon,
    accent: color,
    valueFontSize: 32,
  );

  Widget _buildCard(DepartmentReportTemplate template, bool isOwner) {
    final fieldCount = template.allFields.length;
    final statusColor = template.isActive ? Colors.green : Colors.grey;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isOwner
            ? () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      DepartmentTemplateEditorScreen(template: template),
                ),
              )
            : () => _handleAction('summary', template),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      context.colors.primary,
                      context.colors.primaryContainer,
                    ],
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.assignment,
                  color: context.colors.onPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _buildCompactChip(
                          '${template.steps.length} step(s) · $fieldCount field(s)',
                          Icons.view_list,
                          context.colors.textSecondary,
                        ),
                        _buildCompactChip(
                          template.isActive ? 'Active' : 'Inactive',
                          template.isActive
                              ? Icons.check_circle
                              : Icons.pause_circle_outline,
                          statusColor,
                        ),
                        if (template.missionId != null)
                          _buildCompactChip(
                            'Custom',
                            Icons.star,
                            Colors.amber[700]!,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) => _handleAction(value, template),
                itemBuilder: (context) => [
                  if (isOwner) ...[
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit fields'),
                    ),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(
                        template.isActive ? 'Deactivate' : 'Activate',
                      ),
                    ),
                  ],
                  const PopupMenuItem(
                    value: 'summary',
                    child: Text('View submissions summary'),
                  ),
                  if (isOwner)
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactChip(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleAction(
    String action,
    DepartmentReportTemplate template,
  ) async {
    final provider = context.read<DepartmentReportTemplateProvider>();
    switch (action) {
      case 'edit':
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DepartmentTemplateEditorScreen(template: template),
          ),
        );
      case 'toggle':
        await provider.updateTemplate(
          template.copyWith(isActive: !template.isActive),
        );
      case 'summary':
        if (!mounted) return;
        final user = context.read<AuthProvider>().user;
        final missionId = user?.mission;
        if (missionId == null || missionId.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Your account has no mission assigned.'),
            ),
          );
          return;
        }
        final now = DateTime.now();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DepartmentSummaryScreen(
              template: template,
              year: now.year,
              quarter: ((now.month - 1) ~/ 3) + 1,
              missionId: missionId,
            ),
          ),
        );
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Department'),
            content: Text(
              'Delete "${template.name}"? Already-submitted reports for it are kept, but '
              'District Pastors will no longer be able to fill or edit it. This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('CANCEL'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  'DELETE',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await provider.deleteTemplate(template.id);
        }
    }
  }

  Future<void> _seedDefaults() async {
    final uid = context.read<AuthProvider>().user?.uid ?? 'system';
    await context.read<DepartmentReportTemplateProvider>().seedDefaultsIfEmpty(
      uid,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Default departments are present (seed is a no-op if they already exist).',
        ),
      ),
    );
  }

  Future<void> _showAddTemplateDialog(
    bool isGlobalAdmin,
    UserModel? user,
  ) async {
    if (!isGlobalAdmin &&
        !await requiresPremium(
          context,
          featureName: 'Custom department report templates',
        )) {
      return;
    }
    if (!mounted) return;

    final nameController = TextEditingController();
    final keyController = TextEditingController();

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add New Department Report',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Department Name',
                hintText: 'e.g. SSPM, Wanita',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                keyController.text = _slugify(value);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: keyController,
              decoration: const InputDecoration(
                labelText: 'Key (used internally, letters/numbers/underscore)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('CANCEL'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    if (nameController.text.trim().isEmpty ||
                        keyController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Name and key are both required'),
                        ),
                      );
                      return;
                    }
                    final provider = context
                        .read<DepartmentReportTemplateProvider>();
                    final order = provider.allTemplates.length;
                    await provider.addTemplate(
                      DepartmentReportTemplate(
                        id: '',
                        key: keyController.text.trim(),
                        name: nameController.text.trim(),
                        isActive:
                            false, // stays hidden from District Pastors until it has fields
                        order: order,
                        createdBy: user?.uid,
                        missionId: isGlobalAdmin ? null : user?.mission,
                      ),
                    );
                    if (context.mounted) Navigator.pop(context, true);
                  },
                  child: const Text('CREATE'),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );

    if (created == true && mounted) {
      final provider = context.read<DepartmentReportTemplateProvider>();
      final newTemplate = provider.allTemplates.firstWhere(
        (t) => t.key == keyController.text.trim(),
        orElse: () => provider.allTemplates.last,
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DepartmentTemplateEditorScreen(template: newTemplate),
        ),
      );
    }
  }

  String _slugify(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }
}
