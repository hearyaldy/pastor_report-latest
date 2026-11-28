// lib/screens/department_reports/department_report_pdf_preview_screen.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:pastor_report/utils/app_colors.dart';

/// Generic PDF preview for department reports — [PdfPreview] already gives
/// Print and Share/Save-as-PDF actions in its own toolbar, so this one
/// screen covers both the single-report and the summary export.
class DepartmentReportPdfPreviewScreen extends StatelessWidget {
  final String title;
  final String fileName;
  final Future<Uint8List> Function(PdfPageFormat format) buildPdf;

  const DepartmentReportPdfPreviewScreen({
    super.key,
    required this.title,
    required this.fileName,
    required this.buildPdf,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontSize: 16)),
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: buildPdf,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: fileName,
        loadingWidget: const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
