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
import 'package:pastor_report/utils/theme.dart';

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
      appBar: AppBar(
        title: const Text('Department Report Management'),
        actions: [
          if (isGlobalAdmin)
            IconButton(
              icon: const Icon(Icons.auto_fix_high),
              tooltip:
                  'Seed default departments (Kanak-Kanak, Penatalayanan, SSPM, Wanita)',
              onPressed: _seedDefaults,
            ),
        ],
      ),
      body: Consumer<DepartmentReportTemplateProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.allTemplates.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          final templates = isGlobalAdmin
              ? provider.allTemplates
              : provider.allTemplates
                  .where((t) => t.missionId == null || t.missionId == user?.mission)
                  .toList();
          if (templates.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: templates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _buildCard(
              templates[index],
              isGlobalAdmin || templates[index].missionId == user?.mission,
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddTemplateDialog(isGlobalAdmin, user),
        icon: const Icon(Icons.add),
        label: const Text('Add Department'),
      ),
    );
  }

  Widget _buildCard(DepartmentReportTemplate template, bool isOwner) {
    final fieldCount = template.allFields.length;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              template.isActive ? AppTheme.primary.withValues(alpha: 0.1) : Colors.grey.shade200,
          child: Icon(Icons.assignment,
              color: template.isActive ? AppTheme.primary : Colors.grey),
        ),
        title: Text(template.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          '${template.steps.length} step(s) · $fieldCount field(s)'
          '${template.isActive ? '' : ' · Inactive'}'
          '${template.missionId != null ? ' · Custom' : ''}',
        ),
        onTap: isOwner
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => DepartmentTemplateEditorScreen(template: template)),
                )
            : () => _handleAction('summary', template),
        trailing: PopupMenuButton<String>(
          onSelected: (value) => _handleAction(value, template),
          itemBuilder: (context) => [
            if (isOwner) ...[
              const PopupMenuItem(value: 'edit', child: Text('Edit fields')),
              PopupMenuItem(
                  value: 'toggle', child: Text(template.isActive ? 'Deactivate' : 'Activate')),
            ],
            const PopupMenuItem(value: 'summary', child: Text('View submissions summary')),
            if (isOwner) const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ),
    );
  }

  Future<void> _handleAction(String action, DepartmentReportTemplate template) async {
    final provider = context.read<DepartmentReportTemplateProvider>();
    switch (action) {
      case 'edit':
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DepartmentTemplateEditorScreen(template: template)),
        );
      case 'toggle':
        await provider.updateTemplate(template.copyWith(isActive: !template.isActive));
      case 'summary':
        if (!mounted) return;
        final user = context.read<AuthProvider>().user;
        final missionId = user?.mission;
        if (missionId == null || missionId.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Your account has no mission assigned.')),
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
                'District Pastors will no longer be able to fill or edit it. This cannot be undone.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('DELETE', style: TextStyle(color: Theme.of(context).colorScheme.error)),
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
    await context.read<DepartmentReportTemplateProvider>().seedDefaultsIfEmpty(uid);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Default departments are present (seed is a no-op if they already exist).')),
    );
  }

  Future<void> _showAddTemplateDialog(bool isGlobalAdmin, UserModel? user) async {
    if (!isGlobalAdmin &&
        !await requiresPremium(context, featureName: 'Custom department report templates')) {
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
            const Text('Add New Department Report',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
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
                        const SnackBar(content: Text('Name and key are both required')),
                      );
                      return;
                    }
                    final provider = context.read<DepartmentReportTemplateProvider>();
                    final order = provider.allTemplates.length;
                    await provider.addTemplate(DepartmentReportTemplate(
                      id: '',
                      key: keyController.text.trim(),
                      name: nameController.text.trim(),
                      isActive: false, // stays hidden from District Pastors until it has fields
                      order: order,
                      createdBy: user?.uid,
                      missionId: isGlobalAdmin ? null : user?.mission,
                    ));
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
        MaterialPageRoute(builder: (_) => DepartmentTemplateEditorScreen(template: newTemplate)),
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
