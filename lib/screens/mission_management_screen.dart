// lib/screens/mission_management_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/models/union_model.dart';
import 'package:pastor_report/providers/mission_provider.dart';
import 'package:pastor_report/providers/union_provider.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class MissionManagementScreen extends StatefulWidget {
  const MissionManagementScreen({super.key});

  @override
  State<MissionManagementScreen> createState() =>
      _MissionManagementScreenState();
}

class _MissionManagementScreenState extends State<MissionManagementScreen> {
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // Load missions when screen initializes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final missionProvider =
          Provider.of<MissionProvider>(context, listen: false);
      // Use cached loading to reduce unnecessary database reads
      missionProvider.loadMissions(forceRefresh: false);
      Provider.of<UnionProvider>(context, listen: false).loadUnions();
    });
  }

  List<Mission> get _filteredMissions {
    final missionProvider = Provider.of<MissionProvider>(context);
    if (_searchQuery.isEmpty) return missionProvider.missions;
    return missionProvider.missions.where((mission) {
      return mission.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (mission.code?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
              false) ||
          (mission.description
                  ?.toLowerCase()
                  .contains(_searchQuery.toLowerCase()) ??
              false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: WebWrapper(child: RefreshIndicator(
        onRefresh: () async {
          final missionProvider =
              Provider.of<MissionProvider>(context, listen: false);
          // Force refresh on pull-to-refresh to get latest data
          await missionProvider.loadMissions(forceRefresh: true);
        },
        child: CustomScrollView(
          slivers: [
            _buildModernAppBar(),
            _buildSearchAndFilter(),
            _buildStatsCards(),
            _buildMissionsList(),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      )),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMissionDialog,
        backgroundColor: colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Mission'),
      ),
    );
  }

  Widget _buildModernAppBar() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SliverAppBar(
      expandedHeight: 160,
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
                colorScheme.primary.withOpacity(0.9),
                colorScheme.primaryContainer,
              ],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 60),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.public,
                            size: 28, color: Colors.white),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Mission Management',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              'Manage mission configurations',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withOpacity(0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
          onPressed: () {
            final missionProvider =
                Provider.of<MissionProvider>(context, listen: false);
            // Force refresh when manually clicking refresh button
            missionProvider.loadMissions(forceRefresh: true);
          },
        ),
      ],
    );
  }

  Widget _buildSearchAndFilter() {
    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Search Bar
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color:
                        Theme.of(context).colorScheme.shadow.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                onChanged: (value) => setState(() => _searchQuery = value),
                decoration: InputDecoration(
                  hintText: 'Search missions...',
                  prefixIcon: Icon(Icons.search,
                      color: Theme.of(context).colorScheme.primary),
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
          ],
        ),
      ),
    );
  }

  Widget _buildStatsCards() {
    return SliverToBoxAdapter(
      child: Consumer<MissionProvider>(
        builder: (context, missionProvider, child) {
          final missions = missionProvider.missions;
          final totalMissions = missions.length;
          final activeMissions =
              missions.length; // All missions are active by default

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    'Total Missions',
                    totalMissions.toString(),
                    Icons.public,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildStatCard(
                    'Active Missions',
                    activeMissions.toString(),
                    Icons.check_circle,
                    Colors.green,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.shadow.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const Spacer(),
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissionsList() {
    return SliverToBoxAdapter(
      child: Consumer<MissionProvider>(
        builder: (context, missionProvider, child) {
          if (missionProvider.isLoading) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            );
          }

          final missions = _filteredMissions;

          if (missions.isEmpty) {
            return Container(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(
                    Icons.public_off,
                    size: 64,
                    color: Theme.of(context).dividerColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _searchQuery.isNotEmpty
                        ? 'No missions found'
                        : 'No missions yet',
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
                        : 'Tap the + button to add your first mission',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withOpacity(0.7),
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
              children: missions
                  .map((mission) => _buildMissionCard(mission))
                  .toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMissionCard(Mission mission) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.shadow.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showEditMissionDialog(mission),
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
                        color: colorScheme.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.public,
                        color: colorScheme.primary,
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
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Code: ${mission.code}',
                            style: TextStyle(
                              fontSize: 14,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant),
                      onSelected: (value) {
                        if (value == 'edit') {
                          _showEditMissionDialog(mission);
                        } else if (value == 'delete') {
                          _showDeleteMissionConfirmation(mission);
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.edit, size: 20),
                              SizedBox(width: 12),
                              Text('Edit'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Builder(
                            builder: (context) {
                              final errorColor =
                                  Theme.of(context).colorScheme.error;
                              return Row(
                                children: [
                                  Icon(Icons.delete,
                                      size: 20, color: errorColor),
                                  const SizedBox(width: 12),
                                  Text('Delete',
                                      style: TextStyle(color: errorColor)),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (mission.description != null &&
                    mission.description!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      mission.description!,
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddMissionDialog() {
    final nameController = TextEditingController();
    final codeController = TextEditingController();
    final descriptionController = TextEditingController();
    String? selectedUnionId;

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
                    const Text(
                      'Add New Mission',
                      style: TextStyle(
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
                const SizedBox(height: 16),
                TextField(
                  controller: nameController,
                  autofocus: false,
                  decoration: const InputDecoration(
                    labelText: 'Mission Name',
                    hintText: 'Enter mission name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: codeController,
                  autofocus: false,
                  decoration: const InputDecoration(
                    labelText: 'Mission Code',
                    hintText: 'Enter 3-letter code',
                    border: OutlineInputBorder(),
                  ),
                  maxLength: 3,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: descriptionController,
                  autofocus: false,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Enter mission description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                _buildUnionDropdown(
                  selectedUnionId: selectedUnionId,
                  onChanged: (value) =>
                      setSheetState(() => selectedUnionId = value),
                ),
                const SizedBox(height: 24),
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
                        if (nameController.text.isNotEmpty &&
                            codeController.text.isNotEmpty) {
                          final mission = Mission(
                            id: '', // Will be assigned by Firestore
                            name: nameController.text,
                            code: codeController.text.toUpperCase(),
                            description: descriptionController.text,
                            unionId: selectedUnionId,
                          );

                          Provider.of<MissionProvider>(context, listen: false)
                              .addMission(mission);
                          Navigator.pop(context);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Please fill in all required fields')),
                          );
                        }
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

  /// Optional Union picker shared by the add/edit Mission sheets.
  Widget _buildUnionDropdown({
    required String? selectedUnionId,
    required ValueChanged<String?> onChanged,
  }) {
    return Consumer<UnionProvider>(
      builder: (context, unionProvider, child) {
        final unions = unionProvider.unions;
        // Guard against a stale selection if the union list changes under us.
        final value = unions.any((u) => u.id == selectedUnionId)
            ? selectedUnionId
            : null;
        return DropdownButtonFormField<String?>(
          initialValue: value,
          decoration: const InputDecoration(
            labelText: 'Union (optional)',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('No union'),
            ),
            ...unions.map(
              (union) => DropdownMenuItem<String?>(
                value: union.id,
                child: Text(union.name),
              ),
            ),
          ],
          onChanged: onChanged,
        );
      },
    );
  }

  void _showEditMissionDialog(Mission mission) {
    final nameController = TextEditingController(text: mission.name);
    final codeController = TextEditingController(text: mission.code);
    final descriptionController =
        TextEditingController(text: mission.description ?? '');
    String? selectedUnionId = mission.unionId;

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
                    const Text(
                      'Edit Mission',
                      style: TextStyle(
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
                const SizedBox(height: 16),
                TextField(
                  controller: nameController,
                  autofocus: false,
                  decoration: const InputDecoration(
                    labelText: 'Mission Name',
                    hintText: 'Enter mission name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: codeController,
                  autofocus: false,
                  decoration: const InputDecoration(
                    labelText: 'Mission Code',
                    hintText: 'Enter 3-letter code',
                    border: OutlineInputBorder(),
                  ),
                  maxLength: 3,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: descriptionController,
                  autofocus: false,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Enter mission description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                _buildUnionDropdown(
                  selectedUnionId: selectedUnionId,
                  onChanged: (value) =>
                      setSheetState(() => selectedUnionId = value),
                ),
                const SizedBox(height: 24),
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
                        if (nameController.text.isNotEmpty &&
                            codeController.text.isNotEmpty) {
                          final updatedMission = Mission(
                            id: mission.id,
                            name: nameController.text,
                            code: codeController.text.toUpperCase(),
                            description: descriptionController.text,
                            unionId: selectedUnionId,
                            departments: mission.departments,
                            createdAt: mission.createdAt,
                          );

                          Provider.of<MissionProvider>(context, listen: false)
                              .updateMission(updatedMission);
                          Navigator.pop(context);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Please fill in all required fields')),
                          );
                        }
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

  void _showDeleteMissionConfirmation(Mission mission) {
    final errorColor = Theme.of(context).colorScheme.error;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Mission'),
        content: Text(
            'Are you sure you want to delete ${mission.name}?\n\nThis will also delete all departments in this mission. This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () {
              Provider.of<MissionProvider>(context, listen: false)
                  .deleteMission(mission.id);
              Navigator.pop(context);
            },
            child: Text('DELETE', style: TextStyle(color: errorColor)),
          ),
        ],
      ),
    );
  }
}
