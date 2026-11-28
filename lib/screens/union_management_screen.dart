// lib/screens/union_management_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/union_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/union_provider.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class UnionManagementScreen extends StatefulWidget {
  const UnionManagementScreen({super.key});

  @override
  State<UnionManagementScreen> createState() => _UnionManagementScreenState();
}

class _UnionManagementScreenState extends State<UnionManagementScreen> {
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<UnionProvider>(context, listen: false).loadUnions();
    });
  }

  List<Union> _filteredUnions(List<Union> unions) {
    if (_searchQuery.isEmpty) return unions;
    final query = _searchQuery.toLowerCase();
    return unions.where((union) {
      return union.name.toLowerCase().contains(query) ||
          union.code.toLowerCase().contains(query) ||
          (union.country?.toLowerCase().contains(query) ?? false) ||
          (union.headquarters?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: WebWrapper(
        child: RefreshIndicator(
          onRefresh: () =>
              Provider.of<UnionProvider>(context, listen: false).loadUnions(),
          child: CustomScrollView(
            slivers: [
              _buildAppBar(),
              _buildSearchBar(),
              _buildUnionsList(),
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddUnionDialog,
        backgroundColor: colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Union'),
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
                    child: const Icon(Icons.account_tree,
                        size: 28, color: Colors.white),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Union Management',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Manage the Unions missions belong to',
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
          onPressed: () =>
              Provider.of<UnionProvider>(context, listen: false).loadUnions(),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: TextField(
            onChanged: (value) => setState(() => _searchQuery = value),
            decoration: InputDecoration(
              hintText: 'Search unions...',
              prefixIcon:
                  Icon(Icons.search, color: Theme.of(context).colorScheme.primary),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () => setState(() => _searchQuery = ''),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnionsList() {
    return SliverToBoxAdapter(
      child: Consumer<UnionProvider>(
        builder: (context, unionProvider, child) {
          if (unionProvider.isLoading && unionProvider.unions.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            );
          }

          final unions = _filteredUnions(unionProvider.unions);

          if (unions.isEmpty) {
            return Container(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(Icons.account_tree_outlined,
                      size: 64, color: Theme.of(context).dividerColor),
                  const SizedBox(height: 16),
                  Text(
                    _searchQuery.isNotEmpty ? 'No unions found' : 'No unions yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _searchQuery.isNotEmpty
                        ? 'Try adjusting your search criteria'
                        : 'Tap the + button to add your first union',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          return Container(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: unions.map((union) => _buildUnionCard(union)).toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildUnionCard(Union union) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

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
          onTap: () => _showEditUnionDialog(union),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.account_tree,
                          color: colorScheme.primary, size: 24),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(union.name,
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold)),
                              ),
                              if (!union.isActive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colorScheme.errorContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Inactive',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: colorScheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (union.code.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Code: ${union.code}',
                              style: TextStyle(
                                fontSize: 14,
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          if ((union.country?.isNotEmpty ?? false) ||
                              (union.headquarters?.isNotEmpty ?? false)) ...[
                            const SizedBox(height: 4),
                            Text(
                              [
                                if (union.headquarters?.isNotEmpty ?? false)
                                  union.headquarters!,
                                if (union.country?.isNotEmpty ?? false)
                                  union.country!,
                              ].join(', '),
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, color: colorScheme.onSurfaceVariant),
                      onSelected: (value) {
                        if (value == 'edit') {
                          _showEditUnionDialog(union);
                        } else if (value == 'delete') {
                          _showDeleteUnionConfirmation(union);
                        }
                      },
                      itemBuilder: (context) {
                        // Deleting a Union is Super Admin-only server-side;
                        // hide the option for a plain Admin instead of
                        // letting them hit a permission-denied error.
                        final isSuperAdmin =
                            Provider.of<AuthProvider>(context, listen: false)
                                    .user
                                    ?.isSuperAdmin ??
                                false;
                        return [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(children: [
                              Icon(Icons.edit, size: 20),
                              SizedBox(width: 12),
                              Text('Edit'),
                            ]),
                          ),
                          if (isSuperAdmin)
                            PopupMenuItem(
                              value: 'delete',
                              child: Builder(builder: (context) {
                                final errorColor =
                                    Theme.of(context).colorScheme.error;
                                return Row(children: [
                                  Icon(Icons.delete, size: 20, color: errorColor),
                                  const SizedBox(width: 12),
                                  Text('Delete', style: TextStyle(color: errorColor)),
                                ]);
                              }),
                            ),
                        ];
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddUnionDialog() {
    final nameController = TextEditingController();
    final codeController = TextEditingController();
    final countryController = TextEditingController();
    final headquartersController = TextEditingController();
    bool isActive = true;

    showModalBottomSheet(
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
                    const Text('Add New Union',
                        style:
                            TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Union Name',
                    hintText: 'Enter union name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: codeController,
                  decoration: const InputDecoration(
                    labelText: 'Union Code',
                    hintText: 'Required, e.g. SAU',
                    border: OutlineInputBorder(),
                  ),
                  maxLength: 24,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: headquartersController,
                  decoration: const InputDecoration(
                    labelText: 'Headquarters (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: countryController,
                  decoration: const InputDecoration(
                    labelText: 'Country (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  value: isActive,
                  onChanged: (value) => setSheetState(() => isActive = value),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('CANCEL'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        if (nameController.text.trim().isEmpty ||
                            codeController.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('Name and code are both required')),
                          );
                          return;
                        }
                        final union = Union(
                          id: '',
                          name: nameController.text.trim(),
                          code: codeController.text.trim().toUpperCase(),
                          country: countryController.text.trim(),
                          headquarters: headquartersController.text.trim(),
                          isActive: isActive,
                        );
                        Provider.of<UnionProvider>(context, listen: false)
                            .addUnion(union);
                        Navigator.pop(context);
                      },
                      child: const Text('ADD'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEditUnionDialog(Union union) {
    final nameController = TextEditingController(text: union.name);
    final codeController = TextEditingController(text: union.code);
    final countryController = TextEditingController(text: union.country ?? '');
    final headquartersController =
        TextEditingController(text: union.headquarters ?? '');
    bool isActive = union.isActive;

    showModalBottomSheet(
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
                    const Text('Edit Union',
                        style:
                            TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Union Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: codeController,
                  decoration: const InputDecoration(
                    labelText: 'Union Code',
                    border: OutlineInputBorder(),
                  ),
                  maxLength: 24,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: headquartersController,
                  decoration: const InputDecoration(
                    labelText: 'Headquarters (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: countryController,
                  decoration: const InputDecoration(
                    labelText: 'Country (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  value: isActive,
                  onChanged: (value) => setSheetState(() => isActive = value),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('CANCEL'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        if (nameController.text.trim().isEmpty ||
                            codeController.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('Name and code are both required')),
                          );
                          return;
                        }
                        final updated = Union(
                          id: union.id,
                          name: nameController.text.trim(),
                          code: codeController.text.trim().toUpperCase(),
                          country: countryController.text.trim(),
                          headquarters: headquartersController.text.trim(),
                          isActive: isActive,
                          createdAt: union.createdAt,
                        );
                        Provider.of<UnionProvider>(context, listen: false)
                            .updateUnion(updated);
                        Navigator.pop(context);
                      },
                      child: const Text('UPDATE'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeleteUnionConfirmation(Union union) {
    final errorColor = Theme.of(context).colorScheme.error;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Union'),
        content: Text(
          'Are you sure you want to delete ${union.name}?\n\n'
          'Missions currently assigned to this union will keep their link, '
          'which will then point to a union that no longer exists. '
          'Reassign them first if needed. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () {
              Provider.of<UnionProvider>(context, listen: false)
                  .deleteUnion(union.id);
              Navigator.pop(context);
            },
            child: Text('DELETE', style: TextStyle(color: errorColor)),
          ),
        ],
      ),
    );
  }
}
