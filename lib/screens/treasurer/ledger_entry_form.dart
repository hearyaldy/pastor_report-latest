import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/church_ledger_entry_model.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/services/church_ledger_service.dart';
import 'package:pastor_report/services/financial_report_service.dart';
import 'package:pastor_report/services/ledger_financial_report_sync.dart';
import 'package:pastor_report/utils/app_colors.dart';
import 'package:pastor_report/utils/license_gate.dart';
import 'package:pastor_report/utils/web_wrapper.dart';

const List<LedgerCategory> _creditCategories = [
  LedgerCategory.tithe,
  LedgerCategory.offering,
  LedgerCategory.specialOffering,
  LedgerCategory.otherIncome,
  LedgerCategory.custom,
];

const List<LedgerCategory> _debitCategories = [
  LedgerCategory.utilities,
  LedgerCategory.salary,
  LedgerCategory.maintenance,
  LedgerCategory.otherExpense,
  LedgerCategory.custom,
];

String ledgerCategoryLabel(LedgerCategory category) {
  switch (category) {
    case LedgerCategory.tithe:
      return 'Tithe';
    case LedgerCategory.offering:
      return 'Offering';
    case LedgerCategory.specialOffering:
      return 'Special Offering';
    case LedgerCategory.otherIncome:
      return 'Other Income';
    case LedgerCategory.utilities:
      return 'Utilities';
    case LedgerCategory.salary:
      return 'Salary';
    case LedgerCategory.maintenance:
      return 'Maintenance';
    case LedgerCategory.otherExpense:
      return 'Other Expense';
    case LedgerCategory.custom:
      return 'Custom';
  }
}

/// Most recent Saturday on/before [from] — the default transaction date,
/// since treasurers log Sabbath collections (and may do so a day or two late).
DateTime mostRecentSaturday(DateTime from) {
  final daysSinceSaturday = (from.weekday - DateTime.saturday + 7) % 7;
  return DateTime(from.year, from.month, from.day)
      .subtract(Duration(days: daysSinceSaturday));
}

class LedgerEntryForm extends StatefulWidget {
  final Church church;
  final ChurchLedgerEntry? entry;

  const LedgerEntryForm({super.key, required this.church, this.entry});

  bool get isNewEntry => entry == null;

  @override
  State<LedgerEntryForm> createState() => _LedgerEntryFormState();
}

class _LedgerEntryFormState extends State<LedgerEntryForm> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _customLabelController = TextEditingController();
  final _noteController = TextEditingController();

  // Quick-entry mode (new entries only): one amount field per category, so
  // a treasurer can record Tithe, Offering, Special Offering, etc. for the
  // same Sabbath in a single save instead of repeating the whole form.
  final Map<LedgerCategory, TextEditingController> _amountControllers = {
    for (final c in {..._creditCategories, ..._debitCategories})
      if (c != LedgerCategory.custom) c: TextEditingController(),
  };
  final _customAmountController = TextEditingController();

  late DateTime _date;
  late LedgerTransactionType _type;
  late LedgerCategory _category;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _date = entry?.date ?? mostRecentSaturday(DateTime.now());
    _type = entry?.type ?? LedgerTransactionType.credit;
    _category = entry?.category ?? LedgerCategory.tithe;
    _amountController.text = entry != null ? entry.amount.toStringAsFixed(2) : '';
    _customLabelController.text = entry?.customCategoryLabel ?? '';
    _noteController.text = entry?.note ?? '';
  }

  @override
  void dispose() {
    _amountController.dispose();
    _customLabelController.dispose();
    _customAmountController.dispose();
    _noteController.dispose();
    for (final c in _amountControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<LedgerCategory> get _categoriesForType =>
      _type == LedgerTransactionType.credit ? _creditCategories : _debitCategories;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.lightImpact();
      return;
    }

    if (widget.isNewEntry && !await canSubmitNewReport(context)) {
      return;
    }

    if (!mounted) return;
    final existingReport = await FinancialReportService.instance
        .getReportByChurchAndMonth(widget.church.id, _date);
    if (existingReport != null && existingReport.status == 'submitted') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This month is finalized. Unlock it from Ledger History before adding or editing entries.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isSubmitting = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      if (user == null) throw Exception('User not authenticated');

      final note = _noteController.text.trim();

      if (widget.isNewEntry) {
        final entries = _collectQuickEntries(user.uid, note);
        if (entries.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Enter at least one amount.'),
                backgroundColor: Colors.red,
              ),
            );
            setState(() => _isSubmitting = false);
          }
          return;
        }
        for (final entry in entries) {
          await ChurchLedgerService.instance.createEntry(entry);
        }
      } else {
        final amount = double.parse(_amountController.text);
        final customLabel = _category == LedgerCategory.custom
            ? _customLabelController.text.trim()
            : null;
        final entry = ChurchLedgerEntry(
          id: widget.entry?.id ?? '',
          churchId: widget.church.id,
          districtId: widget.church.districtId,
          date: _date,
          type: _type,
          category: _category,
          customCategoryLabel: customLabel?.isNotEmpty == true ? customLabel : null,
          amount: amount,
          note: note.isNotEmpty ? note : null,
          submittedBy: widget.entry?.submittedBy ?? user.uid,
          createdAt: widget.entry?.createdAt ?? DateTime.now(),
          editedBy: user.uid,
        );
        await ChurchLedgerService.instance.updateEntry(entry);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.isNewEntry
                ? 'Entry recorded successfully'
                : 'Entry updated successfully'),
          ),
        );
        Navigator.pop(context, true);
      }
    } on LedgerMonthFinalizedException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving entry: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Builds one [ChurchLedgerEntry] per category row that has a non-empty
  /// amount, all sharing the same date/type/note — the quick-entry path for
  /// new entries, so Tithe/Offering/Special Offering/etc. can be saved in
  /// one batch instead of one form submission each.
  List<ChurchLedgerEntry> _collectQuickEntries(String uid, String note) {
    final entries = <ChurchLedgerEntry>[];
    final now = DateTime.now();

    for (final category in _categoriesForType) {
      if (category == LedgerCategory.custom) continue;
      final text = _amountControllers[category]!.text.trim();
      if (text.isEmpty) continue;
      final amount = double.tryParse(text);
      if (amount == null || amount <= 0) continue;
      entries.add(ChurchLedgerEntry(
        id: '',
        churchId: widget.church.id,
        districtId: widget.church.districtId,
        date: _date,
        type: _type,
        category: category,
        amount: amount,
        note: note.isNotEmpty ? note : null,
        submittedBy: uid,
        createdAt: now,
      ));
    }

    final customText = _customAmountController.text.trim();
    final customAmount = double.tryParse(customText);
    if (customText.isNotEmpty && customAmount != null && customAmount > 0) {
      entries.add(ChurchLedgerEntry(
        id: '',
        churchId: widget.church.id,
        districtId: widget.church.districtId,
        date: _date,
        type: _type,
        category: LedgerCategory.custom,
        customCategoryLabel: _customLabelController.text.trim(),
        amount: customAmount,
        note: note.isNotEmpty ? note : null,
        submittedBy: uid,
        createdAt: now,
      ));
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
        title: Text(widget.isNewEntry ? 'Add Ledger Entry' : 'Edit Ledger Entry'),
      ),
      body: WebWrapper(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.church.churchName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),

                // Date
                _card(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today),
                    title: const Text('Date'),
                    subtitle: Text(DateFormat('EEEE, d MMMM yyyy').format(_date)),
                    trailing: const Icon(Icons.edit),
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(height: 16),

                // Type
                _card(
                  child: DropdownButtonFormField<LedgerTransactionType>(
                    initialValue: _type,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Type',
                      prefixIcon: Icon(Icons.swap_vert),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: LedgerTransactionType.credit,
                          child: Text('Credit (income)')),
                      DropdownMenuItem(
                          value: LedgerTransactionType.debit,
                          child: Text('Debit (expense)')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _type = value;
                        _category = _categoriesForType.first;
                      });
                    },
                  ),
                ),
                const SizedBox(height: 16),

                if (widget.isNewEntry)
                  ..._quickEntryFields()
                else ...[
                  // Category
                  _card(
                    child: DropdownButtonFormField<LedgerCategory>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        prefixIcon: Icon(Icons.category),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      items: _categoriesForType
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(ledgerCategoryLabel(c)),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _category = value);
                      },
                    ),
                  ),
                  if (_category == LedgerCategory.custom) ...[
                    const SizedBox(height: 16),
                    _card(
                      child: TextFormField(
                        controller: _customLabelController,
                        decoration: const InputDecoration(
                          labelText: 'Custom category name',
                          prefixIcon: Icon(Icons.label_outline),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required for Custom' : null,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Amount
                  _card(
                    child: TextFormField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Amount (RM)',
                        prefixIcon: Icon(Icons.payments),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Required';
                        final amount = double.tryParse(value);
                        if (amount == null) return 'Enter a valid number';
                        if (amount <= 0) return 'Must be greater than zero';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Note
                _card(
                  child: TextFormField(
                    controller: _noteController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      prefixIcon: Icon(Icons.note_alt),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryLight,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(widget.isNewEntry ? 'SAVE ENTRY' : 'UPDATE ENTRY'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One amount field per category for [_type], plus a labeled Custom row —
  /// lets a treasurer fill in Tithe, Offering, Special Offering, etc. for
  /// the same Sabbath and save them all in one batch.
  List<Widget> _quickEntryFields() {
    final rows = <Widget>[];
    for (final category in _categoriesForType) {
      if (category == LedgerCategory.custom) continue;
      rows.add(_card(
        child: TextFormField(
          controller: _amountControllers[category],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '${ledgerCategoryLabel(category)} (RM)',
            prefixIcon: const Icon(Icons.payments),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) return null;
            final amount = double.tryParse(value.trim());
            if (amount == null) return 'Enter a valid number';
            if (amount <= 0) return 'Must be greater than zero';
            return null;
          },
        ),
      ));
      rows.add(const SizedBox(height: 16));
    }

    rows.add(_card(
      child: TextFormField(
        controller: _customAmountController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Custom amount (RM)',
          prefixIcon: Icon(Icons.payments),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) return null;
          final amount = double.tryParse(value.trim());
          if (amount == null) return 'Enter a valid number';
          if (amount <= 0) return 'Must be greater than zero';
          return null;
        },
      ),
    ));
    rows.add(const SizedBox(height: 16));
    rows.add(_card(
      child: TextFormField(
        controller: _customLabelController,
        decoration: const InputDecoration(
          labelText: 'Custom category name',
          prefixIcon: Icon(Icons.label_outline),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        validator: (v) {
          if (_customAmountController.text.trim().isEmpty) return null;
          return (v == null || v.trim().isEmpty)
              ? 'Required when Custom amount is set'
              : null;
        },
      ),
    ));
    rows.add(const SizedBox(height: 16));
    return rows;
  }

  Widget _card({required Widget child}) {
    return Container(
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
      child: child,
    );
  }
}
