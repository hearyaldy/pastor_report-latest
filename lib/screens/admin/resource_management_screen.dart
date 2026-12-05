import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/statistic_card.dart';
// lib/screens/admin/resource_management_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/models/resource_model.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/services/mission_service.dart';
import 'package:pastor_report/services/resource_service.dart';
import 'package:pastor_report/utils/theme_colors.dart';

/// Mission Resource Library — link-based resources (cloud documents,
/// folders, videos, other online links; no file uploads) shared across a
/// mission, mirroring PastorPro-React's `ResourcesSettingsPage.tsx`. Styled
/// the same way as [DepartmentTemplateListScreen] and [AllPastorReportsScreen].
class ResourceManagementScreen extends StatefulWidget {
  const ResourceManagementScreen({super.key});

  @override
  State<ResourceManagementScreen> createState() =>
      _ResourceManagementScreenState();
}

class _ResourceManagementScreenState extends State<ResourceManagementScreen> {
  final ResourceService _resourceService = ResourceService();
  final MissionService _missionService = MissionService();

  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedCards = {};

  List<Resource> _resources = [];
  List<Mission> _missions = [];
  bool _isLoading = true;
  String? _loadError;

  String _searchQuery = '';
  ResourceCategory? _categoryFilter;
  String? _missionFilter;
  String _sortBy = 'Newest First';
  bool _isSortExpanded = false;

  UserModel? get _user => context.read<AuthProvider>().user;
  bool get _canManage => _user?.canManageResources() ?? false;
  bool get _isGlobalAdmin => _user?.canManageMissions() ?? false;

  // A non-manager only sees active links; a manager sees everything for
  // their own scope, matching the React page's `visibleResources`.
  List<Resource> get _visible =>
      _resources.where((r) => r.isActive || _canManage).toList();

  List<Resource> get _filteredResources {
    var filtered = _visible;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered
          .where(
            (r) =>
                r.title.toLowerCase().contains(q) ||
                r.description.toLowerCase().contains(q) ||
                r.tags.any((t) => t.toLowerCase().contains(q)),
          )
          .toList();
    }
    if (_categoryFilter != null) {
      filtered = filtered
          .where((r) => r.displayCategory == _categoryFilter)
          .toList();
    }
    if (_isGlobalAdmin && _missionFilter != null) {
      filtered = filtered.where((r) => r.missionId == _missionFilter).toList();
    }

    filtered = List.of(filtered);
    switch (_sortBy) {
      case 'Name (A-Z)':
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
      case 'Recorded Size':
        filtered.sort((a, b) => (b.fileSize ?? 0).compareTo(a.fileSize ?? 0));
        break;
      case 'Newest First':
      default:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return filtered;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    final user = _user;
    try {
      if (user != null && user.canManageMissions()) {
        final results = await Future.wait([
          _resourceService.getAllResources(),
          _missionService.getAllMissions(),
        ]);
        _resources = results[0] as List<Resource>;
        _missions = results[1] as List<Mission>;
      } else if (user?.mission != null && user!.mission!.isNotEmpty) {
        _resources = await _resourceService.getResourcesByMission(
          user.mission!,
        );
      } else {
        _resources = [];
      }
      if (!mounted) return;
      setState(() => _isLoading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load: $e';
        _isLoading = false;
      });
    }
  }

  bool _canEdit(Resource r) {
    final user = _user;
    if (user == null) return false;
    if (user.canManageMissions()) return true;
    if (user.mission == null || user.mission != r.missionId) return false;
    return user.userRole == UserRole.missionAdmin ||
        user.userRole == UserRole.editor;
  }

  bool _canDelete(Resource r) => _user?.isAdmin ?? false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  _buildModernAppBar(),
                  if (_isLoading)
                    const SliverFillRemaining(
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _buildInfographics(),
                            const SizedBox(height: 16),
                            _buildActiveFiltersChips(),
                          ],
                        ),
                      ),
                    ),
                    _buildResourcesList(),
                  ],
                ],
              ),
            ),
      floatingActionButton: _isLoading ? null : _buildFilterFAB(),
    );
  }

  Widget _buildModernAppBar() {
    final canManage = _canManage;
    return SliverAppBar(
      expandedHeight: 120,
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: context.colors.primary,
      actions: [
        if (canManage)
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add resource link',
            onPressed: () => _showResourceDialog(),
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
              padding: const EdgeInsets.fromLTRB(56, 20, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Mission Resources',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: context.colors.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Shared documents, folders and training links',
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

  Widget _buildInfographics() {
    final visible = _visible;
    final docCount = visible
        .where(
          (r) =>
              r.displayCategory == ResourceCategory.document ||
              r.displayCategory == ResourceCategory.presentation ||
              r.displayCategory == ResourceCategory.spreadsheet,
        )
        .length;
    final folderCount = visible
        .where((r) => r.displayCategory == ResourceCategory.folder)
        .length;
    final videoCount = visible
        .where((r) => r.displayCategory == ResourceCategory.video)
        .length;

    return ResponsiveCardGrid(
      minCardWidth: 130,
      maxColumns: 4,
      children: [
        _buildStatCard(
          'Total',
          '${visible.length}',
          Icons.folder,
          context.colors.primary,
        ),
        _buildStatCard('Docs', '$docCount', Icons.description, Colors.blue),
        _buildStatCard(
          'Folders',
          '$folderCount',
          Icons.folder_open,
          Colors.amber[700]!,
        ),
        _buildStatCard(
          'Videos',
          '$videoCount',
          Icons.play_circle_fill,
          Colors.red,
        ),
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

  Widget _buildActiveFiltersChips() {
    final activeFilters = <Widget>[];

    if (_searchQuery.isNotEmpty) {
      activeFilters.add(
        _buildFilterChip('Search: $_searchQuery', () {
          setState(() {
            _searchQuery = '';
            _searchController.clear();
          });
        }),
      );
    }
    if (_categoryFilter != null) {
      activeFilters.add(
        _buildFilterChip('Type: ${_categoryFilter!.displayName}', () {
          setState(() => _categoryFilter = null);
        }),
      );
    }
    if (_isGlobalAdmin && _missionFilter != null) {
      final name = _missionService.getMissionNameById(_missionFilter);
      activeFilters.add(
        _buildFilterChip('Mission: $name', () {
          setState(() => _missionFilter = null);
        }),
      );
    }
    if (_sortBy != 'Newest First') {
      activeFilters.add(
        _buildFilterChip('Sort: $_sortBy', () {
          setState(() => _sortBy = 'Newest First');
        }),
      );
    }

    if (activeFilters.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.filter_list,
              size: 16,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Active Filters',
              style: TextStyle(
                fontSize: 12,
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () {
                setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                  _categoryFilter = null;
                  _missionFilter = null;
                  _sortBy = 'Newest First';
                });
              },
              child: Text(
                'Clear All',
                style: TextStyle(fontSize: 12, color: context.colors.error),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: activeFilters),
      ],
    );
  }

  Widget _buildFilterChip(String label, VoidCallback onDelete) {
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      deleteIcon: Icon(
        Icons.close,
        size: 16,
        color: context.colors.textSecondary,
      ),
      onDeleted: onDelete,
      backgroundColor: context.colors.withAlpha(context.colors.primary, 0.1),
      side: BorderSide(
        color: context.colors.withAlpha(context.colors.primary, 0.3),
      ),
    );
  }

  Widget _buildFilterFAB() {
    final hasActiveFilters =
        _searchQuery.isNotEmpty ||
        _categoryFilter != null ||
        _missionFilter != null ||
        _sortBy != 'Newest First';

    return FloatingActionButton.extended(
      onPressed: _showFiltersBottomSheet,
      backgroundColor: context.colors.primary,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.filter_list, color: context.colors.onPrimary),
          if (hasActiveFilters)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.primary, width: 1.5),
                ),
              ),
            ),
        ],
      ),
      label: Text('Filters', style: TextStyle(color: context.colors.onPrimary)),
    );
  }

  void _showFiltersBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => StatefulBuilder(
          builder: (context, setSheetState) => Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.colors.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Icon(
                      Icons.filter_list,
                      color: context.colors.primary,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Filter Resources',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    children: [
                      _buildSearchBar(),
                      const SizedBox(height: 16),
                      _buildCategoryFilterDropdown(setSheetState),
                      if (_isGlobalAdmin) ...[
                        const SizedBox(height: 16),
                        _buildMissionFilterDropdown(setSheetState),
                      ],
                      const SizedBox(height: 16),
                      _buildSortFilter(setSheetState),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.check),
                    label: const Text('Apply Filters'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.colors.primary,
                      foregroundColor: context.colors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search titles, descriptions or tags...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        filled: true,
        fillColor: Theme.of(context).inputDecorationTheme.fillColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (value) => setState(() => _searchQuery = value),
    );
  }

  Widget _buildCategoryFilterDropdown(
    void Function(void Function()) setSheetState,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ResourceCategory?>(
          value: _categoryFilter,
          hint: const Text('All Types'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Types')),
            ...ResourceCategory.values.map(
              (c) => DropdownMenuItem(value: c, child: Text(c.displayName)),
            ),
          ],
          onChanged: (value) {
            setSheetState(() {});
            setState(() => _categoryFilter = value);
          },
        ),
      ),
    );
  }

  Widget _buildMissionFilterDropdown(
    void Function(void Function()) setSheetState,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _missionFilter,
          hint: const Text('All visible missions'),
          isExpanded: true,
          icon: Icon(Icons.keyboard_arrow_down, color: context.colors.primary),
          items: [
            const DropdownMenuItem(
              value: null,
              child: Text('All visible missions'),
            ),
            ..._missions.map(
              (m) => DropdownMenuItem(value: m.id, child: Text(m.name)),
            ),
          ],
          onChanged: (value) {
            setSheetState(() {});
            setState(() => _missionFilter = value);
          },
        ),
      ),
    );
  }

  Widget _buildSortFilter(void Function(void Function()) setSheetState) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.colors.withAlpha(context.colors.primary, 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () =>
                setSheetState(() => _isSortExpanded = !_isSortExpanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.sort, color: context.colors.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sort Resources By',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    _sortBy,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.colors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _isSortExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: context.colors.primary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (_isSortExpanded) ...[
            Divider(height: 1, color: context.colors.outline),
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButtonFormField<String>(
                initialValue: _sortBy,
                decoration: InputDecoration(
                  labelText: 'Sort By',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: context.colors.background,
                  prefixIcon: const Icon(Icons.sort_by_alpha),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                isExpanded: true,
                items: const [
                  DropdownMenuItem(
                    value: 'Newest First',
                    child: Text('Newest First'),
                  ),
                  DropdownMenuItem(
                    value: 'Name (A-Z)',
                    child: Text('Name (A-Z)'),
                  ),
                  DropdownMenuItem(
                    value: 'Recorded Size',
                    child: Text('Recorded Size'),
                  ),
                ],
                onChanged: (value) {
                  setSheetState(() {});
                  setState(() => _sortBy = value!);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResourcesList() {
    final filtered = _filteredResources;

    if (filtered.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.folder_off,
                size: 80,
                color: context.colors.emptyStateIcon,
              ),
              const SizedBox(height: 16),
              Text(
                _resources.isEmpty ? 'No resources yet' : 'No resources found',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _resources.isEmpty
                    ? (_canManage
                          ? 'Add a cloud folder, document or video link to get started.'
                          : 'Shared resources for your mission will appear here.')
                    : 'Try adjusting your filters',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _buildResourceCard(filtered[index]),
          childCount: filtered.length,
        ),
      ),
    );
  }

  Widget _buildResourceCard(Resource resource) {
    final isExpanded = _expandedCards.contains(resource.id);
    final canEdit = _canEdit(resource);
    final canDelete = _canDelete(resource);
    final missionName = _isGlobalAdmin
        ? _missionService.getMissionNameById(resource.missionId)
        : null;
    final iconData = _categoryIconFor(resource.displayCategory);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() {
              if (isExpanded) {
                _expandedCards.remove(resource.id);
              } else {
                _expandedCards.add(resource.id);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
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
                      iconData.icon,
                      color: context.colors.onPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          resource.title,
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
                              resource.displayCategory.displayName,
                              iconData.icon,
                              iconData.color,
                            ),
                            _buildCompactChip(
                              resourceProvider(resource.url),
                              Icons.public,
                              Colors.blueGrey,
                            ),
                            if (!resource.isActive)
                              _buildCompactChip(
                                'Inactive',
                                Icons.visibility_off,
                                Colors.grey,
                              ),
                            if (missionName != null)
                              _buildCompactChip(
                                missionName,
                                Icons.business,
                                Colors.teal,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (canEdit || canDelete)
                    PopupMenuButton<String>(
                      onSelected: (value) => _handleAction(value, resource),
                      itemBuilder: (context) => [
                        const PopupMenuItem(value: 'open', child: Text('Open')),
                        if (canEdit)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
                        if (canEdit)
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(
                              resource.isActive ? 'Deactivate' : 'Activate',
                            ),
                          ),
                        if (canDelete)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              'Delete',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                      ],
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => _openResource(resource),
                    ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: context.colors.outline),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (resource.description.isNotEmpty) ...[
                    _buildInfoRow(
                      Icons.notes,
                      'Description',
                      resource.description,
                      context.colors.primary,
                    ),
                    const SizedBox(height: 8),
                  ],
                  _buildInfoRow(
                    Icons.link,
                    'URL',
                    resource.url,
                    context.colors.primary,
                  ),
                  const SizedBox(height: 8),
                  _buildInfoRow(
                    Icons.person,
                    'Added by',
                    resource.uploaderName ?? 'Mission administrator',
                    context.colors.textSecondary,
                  ),
                  const SizedBox(height: 8),
                  _buildInfoRow(
                    Icons.access_time,
                    'Added',
                    DateFormat('MMM dd, yyyy').format(resource.createdAt),
                    context.colors.textSecondary,
                  ),
                  if (resource.tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildInfoRow(
                      Icons.sell_outlined,
                      'Tags',
                      resource.tags.join(', '),
                      context.colors.textSecondary,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  ({IconData icon, Color color}) _categoryIconFor(ResourceCategory category) {
    switch (category) {
      case ResourceCategory.folder:
        return (icon: Icons.folder_open, color: Colors.amber[700]!);
      case ResourceCategory.document:
        return (icon: Icons.description, color: Colors.blue);
      case ResourceCategory.presentation:
        return (icon: Icons.slideshow, color: Colors.orange);
      case ResourceCategory.spreadsheet:
        return (icon: Icons.table_chart, color: Colors.green);
      case ResourceCategory.image:
        return (icon: Icons.image, color: Colors.purple);
      case ResourceCategory.video:
        return (icon: Icons.play_circle_fill, color: Colors.red);
      case ResourceCategory.audio:
        return (icon: Icons.audiotrack, color: Colors.teal);
      case ResourceCategory.other:
        return (icon: Icons.link, color: Colors.grey);
    }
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

  Widget _buildInfoRow(IconData icon, String label, String value, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: context.colors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _handleAction(String action, Resource resource) {
    switch (action) {
      case 'open':
        _openResource(resource);
      case 'edit':
        _showResourceDialog(existing: resource);
      case 'toggle':
        _toggleActive(resource);
      case 'delete':
        _confirmDelete(resource);
    }
  }

  Future<void> _openResource(Resource resource) async {
    final uri = Uri.tryParse(resource.url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open this link')));
    }
  }

  Future<void> _toggleActive(Resource resource) async {
    try {
      await _resourceService.updateResource(
        resource.copyWith(isActive: !resource.isActive),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _confirmDelete(Resource resource) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Resource Link'),
        content: Text(
          'Delete the directory link "${resource.title}"? The cloud-hosted content itself is not deleted.',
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
      try {
        await _resourceService.deleteResource(resource.id);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Resource deleted')));
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error deleting resource: $e')),
          );
        }
      }
    }
  }

  Future<void> _showResourceDialog({Resource? existing}) async {
    final user = _user;
    if (user == null) return;

    List<Mission> missionChoices = _missions;
    if (missionChoices.isEmpty && user.canManageMissions()) {
      missionChoices = await _missionService.getAllMissions();
    }

    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ResourceFormDialog(
        existing: existing,
        currentUser: user,
        missions: missionChoices,
      ),
    );
    if (saved == true) await _load();
  }
}

/// The add/edit form — title, URL (with a live provider + thumbnail hint),
/// resource type, assigned mission, description and tags. Mirrors the
/// React app's `<dialog>` resource editor.
class _ResourceFormDialog extends StatefulWidget {
  final Resource? existing;
  final UserModel currentUser;
  final List<Mission> missions;

  const _ResourceFormDialog({
    required this.existing,
    required this.currentUser,
    required this.missions,
  });

  @override
  State<_ResourceFormDialog> createState() => _ResourceFormDialogState();
}

class _ResourceFormDialogState extends State<_ResourceFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final ResourceService _resourceService = ResourceService();

  late TextEditingController _titleController;
  late TextEditingController _urlController;
  late TextEditingController _descriptionController;
  late TextEditingController _tagsController;
  late ResourceCategory _category;
  String? _missionId;
  bool _isSaving = false;
  String? _error;

  bool get _isEditMode => widget.existing != null;

  // Admin/SuperAdmin pick any mission; Mission Admin/Editor are locked to
  // their own, matching the React page's `allowed` list.
  bool get _missionIsLocked =>
      _isEditMode || !widget.currentUser.canManageMissions();

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _urlController = TextEditingController(text: existing?.url ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _tagsController = TextEditingController(
      text: existing?.tags.join(', ') ?? '',
    );
    _category = existing?.displayCategory ?? ResourceCategory.document;
    _missionId =
        existing?.missionId ??
        (widget.currentUser.canManageMissions()
            ? (widget.missions.isNotEmpty ? widget.missions.first.id : null)
            : widget.currentUser.mission);
    _urlController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _urlController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  String? _missionName(String? id) {
    if (id == null) return null;
    final match = widget.missions.where((m) => m.id == id);
    if (match.isNotEmpty) return match.first.name;
    return widget.currentUser.mission == id ? 'Your mission' : id;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final missionId = _missionId;
    if (missionId == null || missionId.isEmpty) {
      setState(() => _error = 'Select a mission for this resource.');
      return;
    }

    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    if (tags.length > 30 || tags.any((t) => t.length > 80)) {
      setState(
        () =>
            _error = 'Use at most 30 tags, each no longer than 80 characters.',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final linkFields = ResourceLinkFields.forPick(_category);
      final existing = widget.existing;
      final resource = Resource(
        id: existing?.id ?? const Uuid().v4(),
        missionId: missionId,
        title: _titleController.text.trim(),
        category: linkFields.category,
        linkType: linkFields.linkType,
        description: _descriptionController.text.trim(),
        url: _urlController.text.trim(),
        isActive: existing?.isActive ?? true,
        uploadedBy: existing?.uploadedBy ?? widget.currentUser.uid,
        uploaderName: existing?.uploaderName ?? widget.currentUser.displayName,
        createdAt: existing?.createdAt ?? DateTime.now(),
        tags: tags,
      );

      if (_isEditMode) {
        await _resourceService.updateResource(resource);
      } else {
        await _resourceService.createResource(resource);
      }

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _urlController.text.trim();
    final hasUrl = url.isNotEmpty;
    final provider = hasUrl ? resourceProvider(url) : null;
    final thumbnail = hasUrl
        ? resourceThumbnail(
            Resource(
              id: '',
              missionId: '',
              title: '',
              category: _category.name,
              url: url,
              uploadedBy: '',
              createdAt: DateTime.now(),
            ),
          )
        : null;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _isEditMode ? 'Edit resource link' : 'Add resource link',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'All resources must be hosted online (cloud storage or another '
                  'service). PastorPro saves links only — file uploads are not available.',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _titleController,
                          maxLength: 160,
                          decoration: const InputDecoration(
                            labelText: 'Resource title *',
                            hintText: 'e.g. Mission training materials',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Enter a title'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<ResourceCategory>(
                          initialValue: _category,
                          decoration: const InputDecoration(
                            labelText: 'Resource type',
                            border: OutlineInputBorder(),
                          ),
                          items: ResourceCategory.values
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c.displayName),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _category = v);
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _urlController,
                          maxLength: 2048,
                          decoration: const InputDecoration(
                            labelText: 'Resource URL *',
                            hintText: 'https://… or a cloud sharing link',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.url,
                          validator: (v) {
                            final value = v?.trim() ?? '';
                            if (value.isEmpty) return 'Enter a URL';
                            if (!RegExp(r'^https?://.+').hasMatch(value)) {
                              return 'Enter a valid http(s) URL';
                            }
                            return null;
                          },
                        ),
                        if (hasUrl) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Host: ${provider ?? ''}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.colors.textSecondary,
                            ),
                          ),
                          if (thumbnail != null) ...[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                thumbnail,
                                height: 100,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ],
                        ],
                        if (_category == ResourceCategory.folder) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Paste the folder\'s sharing link. Members open it on Google '
                            'Drive, OneDrive or your cloud provider to view its documents.',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (_missionIsLocked)
                          InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Assigned mission',
                              border: OutlineInputBorder(),
                            ),
                            child: Text(
                              _missionName(_missionId) ?? 'Unassigned',
                            ),
                          )
                        else
                          DropdownButtonFormField<String>(
                            initialValue: _missionId,
                            decoration: const InputDecoration(
                              labelText: 'Assigned mission *',
                              border: OutlineInputBorder(),
                            ),
                            items: widget.missions
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m.id,
                                    child: Text(m.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() => _missionId = v),
                            validator: (v) => (v == null || v.isEmpty)
                                ? 'Choose a mission'
                                : null,
                          ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _descriptionController,
                          maxLength: 1000,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Description',
                            hintText: 'Explain what members can find here',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _tagsController,
                          decoration: const InputDecoration(
                            labelText: 'Tags (comma-separated)',
                            hintText: 'training, ministry, forms',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: TextStyle(color: context.colors.error),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.primary,
                        foregroundColor: context.colors.onPrimary,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _isEditMode
                                  ? 'Save changes'
                                  : 'Save resource link',
                            ),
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
}
