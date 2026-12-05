import 'package:pastor_report/widgets/statistic_card.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/providers/mission_license_provider.dart';
import 'package:pastor_report/widgets/license_status_card.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/models/financial_report_model.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/services/financial_report_service.dart';
import 'package:pastor_report/screens/treasurer/ledger_history_screen.dart';
import 'package:pastor_report/screens/treasurer/export_report_screen.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class TreasurerDashboard extends StatefulWidget {
  const TreasurerDashboard({super.key});

  @override
  State<TreasurerDashboard> createState() => _TreasurerDashboardState();
}

class _TreasurerDashboardState extends State<TreasurerDashboard>
    with TickerProviderStateMixin {
  final FinancialReportService _reportService = FinancialReportService();
  final ChurchService _churchService = ChurchService();

  Church? _userChurch;
  List<FinancialReport> _reports = [];
  DateTime _selectedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );
  bool _isLoading = true;

  // Floating Action Menu variables
  bool _isMenuOpen = false;
  late AnimationController _animationController;
  late Animation<double> _rotateAnimation;
  late Animation<double> _scaleAnimation;

  // Track expanded cards
  final Set<String> _expandedReportIds = {};

  @override
  void initState() {
    super.initState();

    // Initialize animation controller
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _rotateAnimation = Tween<double>(begin: 0.0, end: 0.25).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _loadData();
    // Mission license listening is centralized in MainScreen, which wraps
    // every dashboard — no need to trigger it here too.
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;

      if (user == null || user.userRole != UserRole.churchTreasurer) {
        throw Exception('Only Church Treasurers can access this dashboard');
      }

      // Check if user has assigned church
      if (user.churchId == null || user.churchId!.isEmpty) {
        setState(() {
          _isLoading = false;
          _userChurch = null;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No church assigned to your account. Please contact your administrator.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // Get the assigned church
      final church = await _churchService.getChurchById(user.churchId!);

      if (church == null) {
        setState(() {
          _isLoading = false;
          _userChurch = null;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Church not found. Please contact your administrator.',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      _userChurch = church;

      debugPrint(
        '🔍 DASHBOARD DEBUG churchId=${church.id} districtId=${church.districtId} '
        'selectedMonth=${_selectedMonth.toIso8601String()}',
      );

      // Load financial reports for this church
      final reports = await _reportService.getReportsByChurch(
        _userChurch!.id,
        districtId: _userChurch!.districtId,
      );

      debugPrint(
        '🔍 DASHBOARD DEBUG fetched ${reports.length} report(s): '
        '${reports.map((r) => '[${r.id} month=${r.month.toIso8601String()} status=${r.status} tithe=${r.tithe} offerings=${r.offerings}]').join(', ')}',
      );

      setState(() {
        _reports = reports;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('❌ DASHBOARD DEBUG failed to load: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error loading data: $e')));
        setState(() => _isLoading = false);
      }
    }
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
        1,
      );
    });
    _loadData();
  }

  // Get report for the selected month
  FinancialReport? get currentMonthReport {
    if (_reports.isEmpty) return null;

    try {
      return _reports.firstWhere(
        (report) =>
            report.month.year == _selectedMonth.year &&
            report.month.month == _selectedMonth.month,
      );
    } catch (e) {
      return null;
    }
  }

  void _toggleMenu() {
    setState(() {
      _isMenuOpen = !_isMenuOpen;
      if (_isMenuOpen) {
        _animationController.forward();
      } else {
        _animationController.reverse();
      }
    });
  }

  void _closeMenu() {
    if (_isMenuOpen) {
      setState(() {
        _isMenuOpen = false;
        _animationController.reverse();
      });
    }
  }

  Future<void> _createOrEditReport() async {
    _closeMenu(); // Close menu first
    if (_userChurch == null) return;

    // Opens the ledger for the currently selected month — treasurers record
    // Sabbath-by-Sabbath entries here instead of typing one monthly total;
    // the monthly FinancialReport is derived from these automatically.
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LedgerHistoryScreen(
          church: _userChurch!,
          initialMonth: _selectedMonth,
        ),
      ),
    );
    // Entries may have changed the derived monthly total while the ledger
    // screen was open, regardless of how it was dismissed.
    _loadData();
  }

  void _exportReport() {
    _closeMenu(); // Close menu first
    if (_userChurch == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ExportReportScreen(
          church: _userChurch!,
          selectedMonth: _selectedMonth,
        ),
      ),
    );
  }

  void _quickViewSummary() {
    _closeMenu(); // Close menu first
    // Show a quick summary dialog
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.summarize, color: AppColors.primaryLight),
            const SizedBox(width: 12),
            const Text('Quick Summary'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Month: ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (currentMonthReport != null) ...[
              Text('Status: ${currentMonthReport!.status.toUpperCase()}'),
              Text(
                'Total: RM ${currentMonthReport!.totalFinancial.toStringAsFixed(2)}',
              ),
              Text('Tithe: RM ${currentMonthReport!.tithe.toStringAsFixed(2)}'),
              Text(
                'Offerings: RM ${currentMonthReport!.offerings.toStringAsFixed(2)}',
              ),
              Text(
                'Special: RM ${currentMonthReport!.specialOfferings.toStringAsFixed(2)}',
              ),
            ] else ...[
              const Text('Status: No report submitted'),
              const Text('Total: RM 0.00'),
            ],
            const SizedBox(height: 16),
            Text('Total Reports: ${_reports.length}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Visible to every signed-in mission member, status only (no amount) —
  /// nothing shows at all if this mission has no license record yet. A
  /// discreet inline line under the header's church name, not its own section.
  Widget _buildLicenseStatusLine() {
    final mission = context.watch<AuthProvider>().user?.mission;
    if (mission == null || mission.isEmpty) {
      return const SizedBox.shrink();
    }
    return Consumer<MissionLicenseProvider>(
      builder: (context, licenseProvider, _) {
        final license = licenseProvider.ownLicense;
        if (license == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: LicenseStatusCard(license: license),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return NavigationPageSurface(
      pattern: LineBackgroundPattern.ledger,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          maxWidth: 1100,
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: _loadData,
                child: CustomScrollView(
                  slivers: [
                    _buildAppBar(),
                    _buildMonthSelector(),
                    _buildFinancialSummary(),
                    _buildReportsList(),
                    const SliverToBoxAdapter(child: SizedBox(height: 100)),
                  ],
                ),
              ),
              // Invisible barrier to close menu when tapped outside
              if (_isMenuOpen)
                GestureDetector(
                  onTap: _closeMenu,
                  child: Container(color: Colors.transparent),
                ),
            ],
          ),
        ),
        floatingActionButton: navigationActionInset(
          context,
          _buildFloatingActionMenu(),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return NavigationPageHeader(
      title: 'Church Treasury',
      subtitle: _isLoading
          ? 'Loading your church…'
          : (_userChurch?.churchName ?? 'No church assigned'),
      icon: Icons.account_balance_wallet_outlined,
      details: _buildLicenseStatusLine(),
      actions: [
        IconButton(
          icon: const Icon(Icons.file_download_outlined),
          tooltip: 'Export reports',
          onPressed: _exportReport,
        ),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _loadData,
        ),
      ],
    );
  }

  Widget _buildMonthSelector() {
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
              style: IconButton.styleFrom(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
            Expanded(
              child: Center(
                child: Column(
                  children: [
                    Text(
                      DateFormat('MMMM yyyy').format(_selectedMonth),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      currentMonthReport == null
                          ? 'No transactions yet'
                          : 'Transactions recorded',
                      style: TextStyle(
                        fontSize: 13,
                        color: currentMonthReport == null
                            ? Colors.red
                            : Colors.green,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right),
              style: IconButton.styleFrom(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinancialSummary() {
    final report = currentMonthReport;

    // Values to display
    final double tithe = report?.tithe ?? 0;
    final double offerings = report?.offerings ?? 0;
    final double special = report?.specialOfferings ?? 0;
    final double total = tithe + offerings + special;

    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Grand Total Card
            Container(
              padding: const EdgeInsets.all(24),
              decoration: navigationCardDecoration(
                context,
                accent: const Color(0xFF428F82),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.payments_rounded,
                          color: Theme.of(context).colorScheme.onSurface,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        report == null ? 'No Report Data' : 'Total Collection',
                        style: TextStyle(
                          fontSize: 16,
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'RM ${total.toStringAsFixed(2)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                      letterSpacing: -1,
                    ),
                  ),
                  if (report != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('MMMM yyyy').format(report.month),
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (report != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _getStatusIcon(report.status),
                              size: 16,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              report.status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ResponsiveCardGrid(
              minCardWidth: 210,
              maxColumns: 3,
              children: [
                _buildBreakdownCard(
                  'Tithe',
                  tithe,
                  Icons.account_balance,
                  const Color(0xFF5884B8),
                  total > 0 ? tithe / total * 100 : 0,
                ),
                _buildBreakdownCard(
                  'Offerings',
                  offerings,
                  Icons.volunteer_activism,
                  const Color(0xFF428F82),
                  total > 0 ? offerings / total * 100 : 0,
                ),
                _buildBreakdownCard(
                  'Special',
                  special,
                  Icons.card_giftcard,
                  const Color(0xFFBA8A45),
                  total > 0 ? special / total * 100 : 0,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'draft':
        return Colors.grey;
      case 'submitted':
        return Colors.blue;
      case 'approved':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _buildBreakdownCard(
    String title,
    double amount,
    IconData icon,
    Color color,
    double percentage,
  ) => StatisticCard(
    label: title,
    value: 'RM ${amount.toStringAsFixed(2)}',
    icon: icon,
    accent: color,
    valueFontSize: 22,
    supportingText: '${percentage.toStringAsFixed(1)}% of collection',
    progress: percentage / 100,
  );

  Widget _buildReportsList() {
    if (_isLoading) {
      return const SliverFillRemaining(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_reports.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 64,
                color: Theme.of(context).dividerColor,
              ),
              const SizedBox(height: 16),
              Text(
                'No transactions yet',
                style: TextStyle(
                  fontSize: 18,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Record your first Sabbath transaction from the Ledger tab',
                style: TextStyle(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final report = _reports[index];
          return _buildReportCard(report);
        }, childCount: _reports.length),
      ),
    );
  }

  Widget _buildReportCard(FinancialReport report) {
    final isExpanded = _expandedReportIds.contains(report.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Compact header - always visible
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedReportIds.remove(report.id);
                  } else {
                    _expandedReportIds.add(report.id);
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // Icon based on status
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _getStatusColor(
                          report.status,
                        ).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Icon(
                          _getStatusIcon(report.status),
                          color: _getStatusColor(report.status),
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('MMMM yyyy').format(report.month),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (_userChurch != null)
                            Row(
                              children: [
                                Icon(
                                  Icons.church_outlined,
                                  size: 12,
                                  color: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.color,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    _userChurch!.churchName,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(
                                        context,
                                      ).textTheme.bodySmall?.color,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _getStatusColor(
                              report.status,
                            ).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            report.status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: _getStatusColor(report.status),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Icon(
                          isExpanded ? Icons.expand_less : Icons.expand_more,
                          size: 20,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Expanded content - financial details
          if (isExpanded) ...[
            Divider(height: 1, color: Colors.grey.shade200),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Last updated
                  Text(
                    'Updated: ${DateFormat('MMM d, yyyy').format(report.updatedAt ?? report.createdAt)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Financial breakdown
                  ResponsiveCardGrid(
                    minCardWidth: 210,
                    maxColumns: 3,
                    children: [
                      _buildMiniStat('Tithe', report.tithe, Colors.blue),
                      _buildMiniStat(
                        'Offerings',
                        report.offerings,
                        Colors.green,
                      ),
                      _buildMiniStat(
                        'Special',
                        report.specialOfferings,
                        Colors.orange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Total amount
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Total Collection',
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'RM ${report.totalFinancial.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Action buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _editReport(report),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('EDIT'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryLight,
                            side: BorderSide(color: AppColors.primaryLight),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _deleteReport(report),
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('DELETE'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade400,
                            side: BorderSide(color: Colors.red.shade300),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, double value, Color color) =>
      StatisticCard(
        label: label,
        value: 'RM ${value.toStringAsFixed(2)}',
        icon: Icons.account_balance_wallet_outlined,
        accent: color,
        valueFontSize: 18,
        compact: true,
      );

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'draft':
        return Icons.edit_note;
      case 'submitted':
        return Icons.upload_file;
      case 'approved':
        return Icons.check_circle;
      default:
        return Icons.help_outline;
    }
  }

  void _editReport(FinancialReport report) {
    if (_userChurch == null) return;

    // This report's tithe/offerings/special totals are ledger-derived —
    // open the ledger for its month rather than letting the raw totals be
    // hand-edited (a hand edit would just be overwritten by the next
    // ledger entry's sync).
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LedgerHistoryScreen(
          church: _userChurch!,
          initialMonth: report.month,
        ),
      ),
    ).then((_) => _loadData()); // Reload data after editing
  }

  Future<void> _deleteReport(FinancialReport report) async {
    // Confirm deletion
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700),
            const SizedBox(width: 12),
            const Text('Delete Report'),
          ],
        ),
        content: Text(
          'Are you sure you want to delete the report for ${DateFormat('MMMM yyyy').format(report.month)}?\n\nThis action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _reportService.deleteReport(report.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 12),
                Text(
                  'Report for ${DateFormat('MMM yyyy').format(report.month)} deleted',
                ),
              ],
            ),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
        _loadData(); // Reload the list
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting report: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildFloatingActionMenu() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Menu items (shown when menu is open)
        if (_isMenuOpen) ...[
          // Quick Summary button
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: FloatingActionButton(
                heroTag: 'summary',
                onPressed: _quickViewSummary,
                backgroundColor: Colors.blue,
                mini: true,
                tooltip: 'Quick Summary',
                child: const Icon(Icons.summarize),
              ),
            ),
          ),
          // Export Report button
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: FloatingActionButton(
                heroTag: 'export',
                onPressed: _exportReport,
                backgroundColor: Colors.green,
                mini: true,
                tooltip: 'Export Reports',
                child: const Icon(Icons.file_download),
              ),
            ),
          ),
          // Ledger button — opens the Sabbath entry ledger for this month
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: FloatingActionButton(
                heroTag: 'report',
                onPressed: _createOrEditReport,
                backgroundColor: Colors.orange,
                mini: true,
                tooltip: 'Ledger',
                child: const Icon(Icons.menu_book),
              ),
            ),
          ),
        ],
        // Main FAB
        FloatingActionButton(
          onPressed: _toggleMenu,
          backgroundColor: AppColors.primaryLight,
          tooltip: _isMenuOpen ? 'Close Menu' : 'Open Menu',
          child: AnimatedBuilder(
            animation: _rotateAnimation,
            builder: (context, child) {
              return Transform.rotate(
                angle: _rotateAnimation.value * 2 * 3.14159,
                child: Icon(_isMenuOpen ? Icons.close : Icons.add),
              );
            },
          ),
        ),
      ],
    );
  }
}
