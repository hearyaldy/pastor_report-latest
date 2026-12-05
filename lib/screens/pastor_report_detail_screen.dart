// lib/screens/pastor_report_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pastor_report/models/activity_model.dart';
import 'package:pastor_report/screens/department_reports/department_report_pdf_preview_screen.dart';
import 'package:pastor_report/services/activity_export_service.dart';
import 'package:pastor_report/utils/constants.dart';

/// Full-page, read-only view of a single pastor's activity report — opened
/// from [AllPastorReportsScreen] instead of expanding the list card inline.
/// Styled to match the pastor's own activity card on
/// [ActivitiesListScreen] exactly (same rows, icons and colors), with the
/// pastor's name and district/mission added above it, since that context
/// isn't needed on a pastor's own screen but is the point of this one.
class PastorReportDetailScreen extends StatelessWidget {
  final Activity report;
  final String pastorName;
  final String? districtName;
  final String? missionName;
  final double kmCost;

  const PastorReportDetailScreen({
    super.key,
    required this.report,
    required this.pastorName,
    this.districtName,
    this.missionName,
    this.kmCost = 0.50,
  });

  void _openPdfPreview(BuildContext context) {
    final dateStr = DateFormat('yyyy_MM_dd').format(report.date);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DepartmentReportPdfPreviewScreen(
          title: 'Print / Export',
          fileName: 'Pastor_Report_${pastorName.replaceAll(' ', '_')}_$dateStr.pdf',
          buildPdf: (format) => ActivityExportService.instance.buildSingleReportPDFBytes(
            report: report,
            pastorName: pastorName,
            districtName: districtName,
            missionName: missionName,
            kmCost: kmCost,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = isDark ? Colors.grey.shade300 : Colors.grey.shade600;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity Report'),
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'Print / Export PDF',
            onPressed: () => _openPdfPreview(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Who this report belongs to — the extra context a pastor's
                // own activity card doesn't need to show.
                Row(
                  children: [
                    Icon(Icons.person, size: 16, color: AppColors.primaryLight),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        pastorName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                if (districtName != null || missionName != null) ...[
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 24),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        if (districtName != null)
                          Text('District: $districtName', style: TextStyle(fontSize: 12, color: secondaryColor)),
                        if (missionName != null)
                          Text('Mission: $missionName', style: TextStyle(fontSize: 12, color: secondaryColor)),
                      ],
                    ),
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),

                // From here down, identical to ActivitiesListScreen's own
                // _buildActivityCard — same rows, icons and colors.
                Row(
                  children: [
                    Icon(Icons.calendar_today, size: 16, color: AppColors.primaryLight),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('MMM dd, yyyy').format(report.date),
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryLight),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  report.activities,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                if (report.location != null && report.location!.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.location_on, size: 16, color: secondaryColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          report.location!,
                          style: TextStyle(fontSize: 14, color: secondaryColor, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Icon(Icons.directions_car, size: 16, color: secondaryColor),
                    const SizedBox(width: 4),
                    Text('${report.mileage.toStringAsFixed(1)} km', style: TextStyle(fontSize: 14, color: secondaryColor)),
                    const SizedBox(width: 16),
                    Icon(Icons.attach_money, size: 16, color: isDark ? Colors.green.shade300 : Colors.green.shade700),
                    const SizedBox(width: 4),
                    Text(
                      'RM${report.calculateCost(kmCost).toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark ? Colors.green.shade300 : Colors.green.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (report.note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.note, size: 14, color: Colors.grey.shade600),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            report.note,
                            style: TextStyle(fontSize: 13, color: secondaryColor),
                          ),
                        ),
                      ],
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
}
