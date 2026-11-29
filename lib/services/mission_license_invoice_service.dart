// lib/services/mission_license_invoice_service.dart
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pastor_report/models/mission_license_model.dart';
import 'package:pastor_report/models/mission_model.dart';
import 'package:pastor_report/utils/app_colors.dart';

/// Builds a PDF invoice for one mission's license — the setup fee (if
/// still unpaid) and the recurring charge due for the current billing
/// cycle. No email-sending here; the caller shares the resulting PDF via
/// the OS share sheet (e.g. to a Mail app) rather than this app sending
/// email itself.
class MissionLicenseInvoiceService {
  static MissionLicenseInvoiceService? _instance;
  static MissionLicenseInvoiceService get instance {
    _instance ??= MissionLicenseInvoiceService._();
    return _instance!;
  }

  MissionLicenseInvoiceService._();

  static final _brandColor = PdfColor.fromInt(AppColors.primaryLight.toARGB32());
  static final _dateFormat = DateFormat('d MMM yyyy');
  static final _currencyFormat = NumberFormat('#,##0.00');

  String invoiceNumberFor(MissionLicense license, DateTime issuedAt) {
    final shortId =
        license.missionId.length >= 6 ? license.missionId.substring(0, 6) : license.missionId;
    return 'INV-${shortId.toUpperCase()}-${DateFormat('yyyyMMdd').format(issuedAt)}';
  }

  Future<Uint8List> buildInvoicePdfBytes({
    required Mission mission,
    required MissionLicense license,
  }) async {
    final pdf = pw.Document();
    final issuedAt = DateTime.now();
    final invoiceNumber = invoiceNumberFor(license, issuedAt);

    final lineItems = <List<String>>[];
    if (!license.setupFeePaid && license.setupFee > 0) {
      lineItems.add([
        'One-time setup & onboarding fee',
        '1',
        'RM ${_currencyFormat.format(license.setupFee)}',
        'RM ${_currencyFormat.format(license.setupFee)}',
      ]);
    }
    if (license.recurringAmountDue > 0) {
      final period = license.billingCycle == 'annual' ? 'Annual' : 'Monthly';
      lineItems.add([
        '${license.plan.label} Plan subscription ($period, ${license.churchCountAtBilling} churches)',
        '1',
        'RM ${_currencyFormat.format(license.recurringAmountDue)}',
        'RM ${_currencyFormat.format(license.recurringAmountDue)}',
      ]);
    }
    final total = (license.setupFeePaid ? 0 : license.setupFee) + license.recurringAmountDue;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('INVOICE',
                          style: pw.TextStyle(
                              fontSize: 26, fontWeight: pw.FontWeight.bold, color: _brandColor)),
                      pw.SizedBox(height: 4),
                      pw.Text('HaweeInc. - Pastor Report Licensing',
                          style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Invoice #: $invoiceNumber', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Date: ${_dateFormat.format(issuedAt)}',
                          style: const pw.TextStyle(fontSize: 10)),
                      if (license.expiresAt != null)
                        pw.Text('Period ends: ${_dateFormat.format(license.expiresAt!)}',
                            style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 24),
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Bill To', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                    pw.SizedBox(height: 4),
                    pw.Text(mission.name, style: const pw.TextStyle(fontSize: 11)),
                    if (license.billingEmail != null && license.billingEmail!.isNotEmpty)
                      pw.Text(license.billingEmail!, style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
              ),
              pw.SizedBox(height: 24),
              pw.TableHelper.fromTextArray(
                headers: const ['Description', 'Qty', 'Unit Price', 'Amount'],
                data: lineItems,
                headerDecoration: pw.BoxDecoration(color: _brandColor),
                headerStyle:
                    pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.white),
                cellStyle: const pw.TextStyle(fontSize: 10),
                border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                cellAlignments: {
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                },
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(1.3),
                  3: const pw.FlexColumnWidth(1.3),
                },
              ),
              pw.SizedBox(height: 16),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(6)),
                  child: pw.Text('Total Due: RM ${_currencyFormat.format(total)} ${license.currency}',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
                ),
              ),
              pw.SizedBox(height: 24),
              pw.Text('Payment Method', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
              pw.SizedBox(height: 4),
              pw.Text('Bank transfer - payment details to be confirmed separately.',
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              if (license.notes != null && license.notes!.isNotEmpty) ...[
                pw.SizedBox(height: 16),
                pw.Text('Notes', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                pw.SizedBox(height: 4),
                pw.Text(license.notes!, style: const pw.TextStyle(fontSize: 10)),
              ],
            ],
          );
        },
      ),
    );

    return pdf.save();
  }
}
