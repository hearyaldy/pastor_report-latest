import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pastor_report/models/church_ledger_entry_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/screens/treasurer/ledger_entry_form.dart' show ledgerCategoryLabel;
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/ledger_report_totals.dart';

/// Builds PDF bytes for a church ledger period report. Generation lives
/// here, separate from persistence (ChurchLedgerService) — the caller
/// screen handles saving/sharing the returned bytes, matching the
/// division of responsibility in department_report_pdf_service.dart.
class LedgerPdfService {
  static LedgerPdfService? _instance;
  static LedgerPdfService get instance {
    _instance ??= LedgerPdfService._();
    return _instance!;
  }

  LedgerPdfService._();

  static final _brandColor = PdfColor.fromInt(AppColors.primaryLight.toARGB32());
  static final _dateFormat = DateFormat('d MMM yyyy');

  pw.Widget _brandHeader(String title, String subtitle) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: _brandColor,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
          pw.SizedBox(height: 6),
          pw.Text(subtitle, style: const pw.TextStyle(fontSize: 13, color: PdfColors.white)),
        ],
      ),
    );
  }

  pw.Widget _sectionTitle(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(title,
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _brandColor)),
    );
  }

  pw.Widget _rowsTable(List<MapEntry<String, String>> rows) {
    if (rows.isEmpty) return pw.SizedBox();
    return pw.TableHelper.fromTextArray(
      cellAlignment: pw.Alignment.centerLeft,
      cellAlignments: {1: pw.Alignment.centerRight},
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      headers: const ['Field', 'Value'],
      data: rows.map((r) => [r.key, r.value]).toList(),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
      cellStyle: const pw.TextStyle(fontSize: 10),
      columnWidths: {0: const pw.FlexColumnWidth(2), 1: const pw.FlexColumnWidth(1)},
    );
  }

  pw.Widget _entriesTable(List<ChurchLedgerEntry> entries) {
    if (entries.isEmpty) return pw.SizedBox();
    return pw.TableHelper.fromTextArray(
      cellAlignment: pw.Alignment.centerLeft,
      cellAlignments: {3: pw.Alignment.centerRight},
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      headers: const ['Date', 'Type', 'Category', 'Amount (RM)', 'Note'],
      data: entries
          .map((e) => [
                _dateFormat.format(e.date),
                e.type == LedgerTransactionType.credit ? 'Credit' : 'Debit',
                ledgerCategoryLabel(e.category) +
                    (e.customCategoryLabel != null ? ' (${e.customCategoryLabel})' : ''),
                (e.type == LedgerTransactionType.credit ? '+' : '-') +
                    e.amount.toStringAsFixed(2),
                e.note ?? '',
              ])
          .toList(),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
      cellStyle: const pw.TextStyle(fontSize: 9),
    );
  }

  Future<Uint8List> buildPeriodReportPdfBytes({
    required Church church,
    required List<ChurchLedgerEntry> entries,
    required String periodLabel,
    required double openingBalance,
  }) async {
    final totals = ledgerCategoryTotals(entries);
    final endingBalance = ledgerRunningBalance(entries, openingBalance: openingBalance);

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          _brandHeader('Church Ledger Report', '${church.churchName} - $periodLabel'),
          pw.SizedBox(height: 12),
          _sectionTitle('Summary'),
          _rowsTable([
            MapEntry('Opening balance', 'RM ${openingBalance.toStringAsFixed(2)}'),
            MapEntry('Total income', 'RM ${totals.totalIncome.toStringAsFixed(2)}'),
            MapEntry('Total expense', 'RM ${totals.totalExpense.toStringAsFixed(2)}'),
            MapEntry('Net', 'RM ${totals.net.toStringAsFixed(2)}'),
            MapEntry('Ending balance', 'RM ${endingBalance.toStringAsFixed(2)}'),
          ]),
          _sectionTitle('By Category'),
          _rowsTable(
            totals.categoryTotals.entries
                .map((e) => MapEntry(ledgerCategoryLabel(e.key), 'RM ${e.value.toStringAsFixed(2)}'))
                .toList(),
          ),
          _sectionTitle('Transactions'),
          _entriesTable(entries),
        ],
      ),
    );

    return pdf.save();
  }
}
