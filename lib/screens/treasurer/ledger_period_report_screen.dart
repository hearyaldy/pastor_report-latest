import 'package:pastor_report/widgets/statistic_card.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:flutter/material.dart';
import 'package:pastor_report/models/church_ledger_entry_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/screens/treasurer/ledger_entry_form.dart';
import 'package:pastor_report/services/church_ledger_service.dart';
import 'package:pastor_report/services/ledger_pdf_service.dart';
import 'package:pastor_report/services/platform_file_service.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/ledger_report_totals.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

enum LedgerPeriodType { month, quarter, year }

class LedgerPeriod {
  final DateTime start;
  final DateTime end;
  final String label;
  LedgerPeriod(this.start, this.end, this.label);
}

LedgerPeriod resolveLedgerPeriod(
  LedgerPeriodType type,
  int year,
  int periodIndex,
) {
  switch (type) {
    case LedgerPeriodType.month:
      final start = DateTime(year, periodIndex, 1);
      final end = DateTime(year, periodIndex + 1, 0, 23, 59, 59);
      const names = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
      return LedgerPeriod(start, end, '${names[periodIndex - 1]} $year');
    case LedgerPeriodType.quarter:
      final startMonth = (periodIndex - 1) * 3 + 1;
      final start = DateTime(year, startMonth, 1);
      final end = DateTime(year, startMonth + 3, 0, 23, 59, 59);
      return LedgerPeriod(start, end, 'Q$periodIndex $year');
    case LedgerPeriodType.year:
      return LedgerPeriod(
        DateTime(year, 1, 1),
        DateTime(year, 12, 31, 23, 59, 59),
        '$year',
      );
  }
}

class LedgerPeriodReportScreen extends StatefulWidget {
  final Church church;

  const LedgerPeriodReportScreen({super.key, required this.church});

  @override
  State<LedgerPeriodReportScreen> createState() =>
      _LedgerPeriodReportScreenState();
}

class _LedgerPeriodReportScreenState extends State<LedgerPeriodReportScreen> {
  LedgerPeriodType _periodType = LedgerPeriodType.month;
  late int _year;
  late int _periodIndex;
  bool _loading = true;
  bool _exporting = false;
  List<ChurchLedgerEntry> _entries = [];
  double _openingBalance = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _periodIndex = now.month;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final period = resolveLedgerPeriod(_periodType, _year, _periodIndex);
    try {
      final entries = await ChurchLedgerService.instance
          .getLedgerEntriesByChurch(
            widget.church.id,
            startDate: period.start,
            endDate: period.end,
          );
      final priorEntries = await ChurchLedgerService.instance
          .getLedgerEntriesForRunningBalance(
            widget.church.id,
            asOfDate: period.start.subtract(const Duration(days: 1)),
          );
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _openingBalance = ledgerRunningBalance(priorEntries);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load report: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _onPeriodChanged() {
    if (_periodType == LedgerPeriodType.month) {
      _periodIndex = _periodIndex.clamp(1, 12);
    } else if (_periodType == LedgerPeriodType.quarter) {
      _periodIndex = _periodIndex.clamp(1, 4);
    }
    _load();
  }

  Future<void> _exportPdf() async {
    setState(() => _exporting = true);
    try {
      final period = resolveLedgerPeriod(_periodType, _year, _periodIndex);
      final bytes = await LedgerPdfService.instance.buildPeriodReportPdfBytes(
        church: widget.church,
        entries: _entries,
        periodLabel: period.label,
        openingBalance: _openingBalance,
      );
      await PlatformFileService.getInstance().saveAndShareFile(
        fileName:
            'ledger_report_${widget.church.churchName}_${period.label}.pdf'
                .replaceAll(' ', '_'),
        bytes: bytes,
        mimeType: 'application/pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export PDF: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = ledgerCategoryTotals(_entries);
    final endingBalance = ledgerRunningBalance(
      _entries,
      openingBalance: _openingBalance,
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
        title: const Text('Ledger Period Report'),
        actions: [
          IconButton(
            icon: _exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.picture_as_pdf),
            tooltip: 'Export PDF',
            onPressed: _exporting || _entries.isEmpty ? null : _exportPdf,
          ),
        ],
      ),
      body: WebWrapper(
        child: Column(
          children: [
            _buildSelectorCard(),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _summaryCard(totals, endingBalance),
                    const SizedBox(height: 16),
                    _categoryBreakdown(totals),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectorCard() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<LedgerPeriodType>(
              initialValue: _periodType,
              decoration: const InputDecoration(
                labelText: 'Period',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: LedgerPeriodType.month,
                  child: Text('Month'),
                ),
                DropdownMenuItem(
                  value: LedgerPeriodType.quarter,
                  child: Text('Quarter'),
                ),
                DropdownMenuItem(
                  value: LedgerPeriodType.year,
                  child: Text('Year'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _periodType = value);
                _onPeriodChanged();
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: _year,
              decoration: const InputDecoration(
                labelText: 'Year',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              items: [
                for (
                  var y = DateTime.now().year - 2;
                  y <= DateTime.now().year;
                  y++
                )
                  DropdownMenuItem(value: y, child: Text('$y')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _year = value);
                _onPeriodChanged();
              },
            ),
          ),
          if (_periodType != LedgerPeriodType.year) ...[
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _periodIndex.clamp(
                  1,
                  _periodType == LedgerPeriodType.month ? 12 : 4,
                ),
                decoration: InputDecoration(
                  labelText: _periodType == LedgerPeriodType.month
                      ? 'Month'
                      : 'Quarter',
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                items: _periodType == LedgerPeriodType.month
                    ? [
                        for (var m = 1; m <= 12; m++)
                          DropdownMenuItem(value: m, child: Text('$m')),
                      ]
                    : const [
                        DropdownMenuItem(value: 1, child: Text('Q1')),
                        DropdownMenuItem(value: 2, child: Text('Q2')),
                        DropdownMenuItem(value: 3, child: Text('Q3')),
                        DropdownMenuItem(value: 4, child: Text('Q4')),
                      ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _periodIndex = value);
                  _onPeriodChanged();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryCard(LedgerTotals totals, double endingBalance) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Summary',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      ResponsiveCardGrid(
        minCardWidth: 210,
        maxColumns: 3,
        children: [
          StatisticCard(
            label: 'Opening balance',
            value: 'RM ${_openingBalance.toStringAsFixed(2)}',
            icon: Icons.account_balance_wallet_outlined,
            accent: AppColors.primaryLight,
            valueFontSize: 22,
          ),
          StatisticCard(
            label: 'Total income',
            value: 'RM ${totals.totalIncome.toStringAsFixed(2)}',
            icon: Icons.south_west_rounded,
            accent: Colors.green,
            valueFontSize: 22,
          ),
          StatisticCard(
            label: 'Total expense',
            value: 'RM ${totals.totalExpense.toStringAsFixed(2)}',
            icon: Icons.north_east_rounded,
            accent: Colors.red,
            valueFontSize: 22,
          ),
          StatisticCard(
            label: 'Net',
            value: 'RM ${totals.net.toStringAsFixed(2)}',
            icon: Icons.balance_outlined,
            accent: AppColors.primaryLight,
            valueFontSize: 22,
          ),
          StatisticCard(
            label: 'Ending balance',
            value: 'RM ${endingBalance.toStringAsFixed(2)}',
            icon: Icons.account_balance_outlined,
            accent: AppColors.primaryLight,
            valueFontSize: 22,
          ),
        ],
      ),
    ],
  );

  Widget _categoryBreakdown(LedgerTotals totals) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'By Category',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 12),
          if (totals.categoryTotals.isEmpty)
            const Text('No entries for this period.')
          else
            ...totals.categoryTotals.entries.map(
              (e) => _row(ledgerCategoryLabel(e.key), e.value),
            ),
        ],
      ),
    );
  }

  Widget _row(String label, double value, {bool bold = false, Color? color}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text('RM ${value.toStringAsFixed(2)}', style: style),
        ],
      ),
    );
  }
}
