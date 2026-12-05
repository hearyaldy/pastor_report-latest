import 'package:pastor_report/widgets/statistic_card.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/church_ledger_entry_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/screens/treasurer/ledger_entry_form.dart';
import 'package:pastor_report/screens/treasurer/ledger_period_report_screen.dart';
import 'package:pastor_report/services/church_ledger_service.dart';
import 'package:pastor_report/services/financial_report_service.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/ledger_report_totals.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

class LedgerHistoryScreen extends StatefulWidget {
  final Church church;
  final DateTime? initialMonth;

  const LedgerHistoryScreen({
    super.key,
    required this.church,
    this.initialMonth,
  });

  @override
  State<LedgerHistoryScreen> createState() => _LedgerHistoryScreenState();
}

class _LedgerHistoryScreenState extends State<LedgerHistoryScreen> {
  late DateTime _month = widget.initialMonth != null
      ? DateTime(widget.initialMonth!.year, widget.initialMonth!.month, 1)
      : DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _loading = true;
  List<ChurchLedgerEntry> _entries = [];
  double _openingBalance = 0;
  bool _isFinalized = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final entries = await ChurchLedgerService.instance
          .getLedgerEntriesByChurch(widget.church.id, month: _month);
      final startOfMonth = DateTime(_month.year, _month.month, 1);
      final priorEntries = await ChurchLedgerService.instance
          .getLedgerEntriesForRunningBalance(
            widget.church.id,
            asOfDate: startOfMonth.subtract(const Duration(days: 1)),
          );
      final report = await FinancialReportService.instance
          .getReportByChurchAndMonth(widget.church.id, _month);

      if (!mounted) return;
      setState(() {
        _entries = entries;
        _openingBalance = ledgerRunningBalance(priorEntries);
        _isFinalized = report?.status == 'submitted';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load ledger: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _changeMonth(int deltaMonths) {
    setState(
      () => _month = DateTime(_month.year, _month.month + deltaMonths, 1),
    );
    _load();
  }

  Future<void> _toggleFinalize() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.user?.uid ?? '';
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(_isFinalized ? 'Unlock Month' : 'Finalize Month'),
            content: Text(
              _isFinalized
                  ? 'This will reopen ${DateFormat('MMMM yyyy').format(_month)} for editing.'
                  : 'This will lock ${DateFormat('MMMM yyyy').format(_month)}. No further ledger entries can be added or edited for this month until it is unlocked.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLight,
                  foregroundColor: Colors.white,
                ),
                child: Text(_isFinalized ? 'UNLOCK' : 'FINALIZE'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    try {
      if (_isFinalized) {
        await FinancialReportService.instance.unlockMonth(
          widget.church.id,
          _month,
          editedBy: uid,
        );
      } else {
        await FinancialReportService.instance.finalizeMonth(
          widget.church.id,
          _month,
          editedBy: uid,
        );
      }
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = ledgerCategoryTotals(_entries);
    final runningBalance = ledgerRunningBalance(
      _entries,
      openingBalance: _openingBalance,
    );

    return NavigationPageSurface(
      pattern: LineBackgroundPattern.ledger,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ledger History'),
          actions: [
            IconButton(
              icon: const Icon(Icons.bar_chart),
              tooltip: 'Period Report',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      LedgerPeriodReportScreen(church: widget.church),
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.transparent,
        body: WebWrapper(
          maxWidth: 1100,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
                    children: [
                      _monthSelectorCard(),
                      const SizedBox(height: 16),
                      ResponsiveCardGrid(
                        minCardWidth: 210,
                        maxColumns: 3,
                        children: [
                          _breakdownCard(
                            'Income',
                            totals.totalIncome,
                            Icons.arrow_downward,
                            const Color(0xFF428F82),
                          ),
                          _breakdownCard(
                            'Expense',
                            totals.totalExpense,
                            Icons.arrow_upward,
                            const Color(0xFFB67588),
                          ),
                          _breakdownCard(
                            'Balance',
                            runningBalance,
                            Icons.account_balance,
                            const Color(0xFF5884B8),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _toggleFinalize,
                          icon: Icon(
                            _isFinalized ? Icons.lock_open : Icons.lock_outline,
                          ),
                          label: Text(
                            _isFinalized ? 'UNLOCK MONTH' : 'FINALIZE MONTH',
                          ),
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
                      const SizedBox(height: 16),
                      if (_entries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.receipt_long_outlined,
                                  size: 64,
                                  color: Theme.of(context).dividerColor,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No entries for this month yet',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Theme.of(
                                      context,
                                    ).textTheme.bodySmall?.color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ..._entries.map((entry) => _entryCard(entry)),
                    ],
                  ),
                ),
        ),
        floatingActionButton: navigationActionInset(
          context,
          _isFinalized
              ? null
              : FloatingActionButton(
                  backgroundColor: AppColors.primaryLight,
                  onPressed: () async {
                    final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            LedgerEntryForm(church: widget.church),
                      ),
                    );
                    if (result == true) _load();
                  },
                  child: const Icon(Icons.add, color: Colors.white),
                ),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() => navigationCardDecoration(context);

  Widget _monthSelectorCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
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
                    DateFormat('MMMM yyyy').format(_month),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: (_isFinalized ? Colors.orange : Colors.grey)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _isFinalized ? 'SUBMITTED (LOCKED)' : 'DRAFT',
                      style: TextStyle(
                        color: _isFinalized
                            ? Colors.orange
                            : Colors.grey.shade600,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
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
    );
  }

  Widget _breakdownCard(
    String title,
    double amount,
    IconData icon,
    Color color,
  ) => StatisticCard(
    label: title,
    value: 'RM ${amount.toStringAsFixed(2)}',
    icon: icon,
    accent: color,
    valueFontSize: 22,
  );

  Future<void> _editEntry(ChurchLedgerEntry entry) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            LedgerEntryForm(church: widget.church, entry: entry),
      ),
    );
    if (result == true) _load();
  }

  Future<void> _deleteEntry(ChurchLedgerEntry entry) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('Delete Entry'),
            content: Text(
              'Delete this ${ledgerCategoryLabel(entry.category)} entry of '
              'RM ${entry.amount.toStringAsFixed(2)} from '
              '${DateFormat('d MMM yyyy').format(entry.date)}?\n\nThis cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('DELETE'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    try {
      await ChurchLedgerService.instance.deleteEntry(entry.id);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete entry: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _entryCard(ChurchLedgerEntry entry) {
    final isCredit = entry.type == LedgerTransactionType.credit;
    final color = isCredit ? Colors.green : Colors.red;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: _cardDecoration(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                    color: color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ledgerCategoryLabel(entry.category) +
                            (entry.customCategoryLabel != null
                                ? ' — ${entry.customCategoryLabel}'
                                : ''),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${DateFormat('EEE, d MMM').format(entry.date)}'
                        '${entry.note != null ? ' · ${entry.note}' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${isCredit ? '+' : '-'}RM ${entry.amount.toStringAsFixed(2)}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: color),
                ),
              ],
            ),
            if (!_isFinalized)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: () => _editEntry(entry),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    color: AppColors.primaryLight,
                    tooltip: 'Edit',
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: () => _deleteEntry(entry),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    color: Colors.red,
                    tooltip: 'Delete',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
