// lib/services/department_report_pdf_service.dart
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pastor_report/models/department_report_template_model.dart';
import 'package:pastor_report/models/quarterly_department_report_model.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/department_report_aggregator.dart';
import 'package:pastor_report/utils/department_report_formatting.dart';

/// Builds PDF bytes for a single filled department report and for the
/// consolidated summary — both generic over any [DepartmentReportTemplate].
class DepartmentReportPdfService {
  static DepartmentReportPdfService? _instance;
  static DepartmentReportPdfService get instance {
    _instance ??= DepartmentReportPdfService._();
    return _instance!;
  }

  DepartmentReportPdfService._();

  static final _brandColor = PdfColor.fromInt(AppColors.primaryLight.toARGB32());
  static final _dateFormat = DateFormat('d MMM yyyy, h:mm a');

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

  /// One church's filled report — one section per [TemplateStep].
  Future<Uint8List> buildReportPdfBytes({
    required DepartmentReportTemplate template,
    required QuarterlyDepartmentReport report,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          _brandHeader(
            '${template.name} Report',
            '${report.churchName} · Q${report.quarter} ${report.year}',
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Submitted by ${report.submittedByName} on ${_dateFormat.format(report.submittedAt)}'
            '${report.editedBy != null && report.updatedAt != null ? '\nLast updated ${_dateFormat.format(report.updatedAt!)}' : ''}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          for (final step in template.steps) ...[
            _sectionTitle(step.title),
            _rowsTable(displayRowsForStep(step, report)),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  /// Consolidated summary — header stats, generic field totals, and a
  /// per-church breakdown, matching what DepartmentSummaryScreen shows.
  Future<Uint8List> buildSummaryPdfBytes({
    required DepartmentReportTemplate template,
    required TemplateAggregate aggregate,
    required List<QuarterlyDepartmentReport> reports,
    required int year,
    required int quarter,
  }) async {
    final pdf = pw.Document();

    final grouped = <String, List<FieldAggregate>>{};
    for (final f in aggregate.fields) {
      grouped.putIfAbsent(f.repeatLabel ?? '', () => []).add(f);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          _brandHeader('${template.name} — Summary', 'Q$quarter $year'),
          pw.SizedBox(height: 12),
          pw.Text(
            '${aggregate.submittedCount} of ${aggregate.totalChurches} churches submitted',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
          ),
          _sectionTitle('Totals'),
          for (final entry in grouped.entries) ...[
            if (entry.key.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
                child: pw.Text(entry.key, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
              ),
            _rowsTable(entry.value
                .map((f) => MapEntry(f.label, _formatAggregate(f)))
                .where((r) => r.value.isNotEmpty)
                .toList()),
          ],
          for (final report in reports) ...[
            _sectionTitle(report.churchName),
            pw.Text('Submitted by ${report.submittedByName}',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            _rowsTable(displayRowsForReport(template, report)),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  String _formatAggregate(FieldAggregate f) {
    if (f.total != null) {
      final prefix = f.prefix != null ? '${f.prefix} ' : '';
      return f.type == FieldType.currency ? '$prefix${f.total!.toStringAsFixed(2)}' : '${f.total}';
    }
    if (f.trueCount != null) return '${f.trueCount}';
    if (f.tally != null && f.tally!.isNotEmpty) {
      return f.tally!.entries.map((e) => '${e.key}: ${e.value}').join(', ');
    }
    return '';
  }
}
