import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart';
import '../../providers/capture_provider.dart';
import '../../providers/expense_provider.dart';
import '../../theme/app_theme.dart';
import '../home/home_shell.dart';
import 'batch_expense_review_screen.dart';
import 'ocr_capture_screen.dart';
import 'voice_capture_screen.dart';

class ExpenseFormScreen extends StatefulWidget {
  final ExpenseScope scope;
  final String? householdId;
  final Expense? existing;

  const ExpenseFormScreen({
    super.key,
    required this.scope,
    this.householdId,
    this.existing,
  });

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _remarkCtrl;
  late int? _categoryId;
  late DateTime _date;
  late InputSource _source;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amountCtrl = TextEditingController(
      text: e == null ? '' : (e.amount % 1 == 0 ? e.amount.toInt().toString() : e.amount.toString()),
    );
    _remarkCtrl = TextEditingController(text: e?.remark ?? '');
    _categoryId = e?.categoryId;
    _date = e?.expenseDate ?? DateTime.now();
    _source = e?.inputSource ?? InputSource.manual;
    final provider = context.read<ExpenseProvider>();
    if (_categoryId == null && provider.categories.isNotEmpty) {
      _categoryId = provider.categories.first.id;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  ExpenseDraft _draft() => ExpenseDraft(
        amount: double.parse(_amountCtrl.text.trim()),
        categoryId: _categoryId ?? 0,
        remark: _remarkCtrl.text.trim(),
        expenseDate: _date,
        inputSource: _source,
        scope: widget.scope,
        householdId: widget.scope == ExpenseScope.shared ? widget.householdId : null,
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final provider = context.read<ExpenseProvider>();
    final ok = await provider.saveExpense(_draft(), existingId: widget.existing?.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop();
    } else {
      final message = widget.scope == ExpenseScope.personal
          ? provider.personalError
          : provider.sharedErrors[widget.householdId ?? ''];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? 'Could not save the expense.')),
      );
    }
  }

  void _addToQueue() {
    if (!_formKey.currentState!.validate()) return;
    context.read<ExpenseProvider>().addDraft(_draft());
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BatchExpenseReviewScreen()),
    );
  }

  void _openOcrCapture() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider(
          create: (_) => CaptureProvider(),
          child: OcrCaptureScreen(
            scope: widget.scope,
            householdId: widget.householdId,
          ),
        ),
      ),
    );
  }

  void _openVoiceCapture() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider(
          create: (_) => CaptureProvider(),
          child: VoiceCaptureScreen(
            scope: widget.scope,
            householdId: widget.householdId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();
    final editing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.scope == ExpenseScope.personal
              ? (editing ? 'Edit Personal Expense' : 'Add Personal Expense')
              : (editing ? 'Edit Shared Expense' : 'Add Shared Expense'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.scope == ExpenseScope.personal)
                  const _ScopeNote(
                    icon: Icons.person_outline,
                    text: 'This expense is private to your account.',
                  )
                else
                  const _ScopeNote(
                    icon: Icons.home_work_outlined,
                    text: 'This expense is shared with the whole household.',
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount (Rs.)',
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                  validator: (v) {
                    final value = double.tryParse(v?.trim() ?? '');
                    if (value == null) return 'Enter a number';
                    if (value <= 0) return 'Amount must be greater than zero';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: provider.categories
                      .map<DropdownMenuItem<int>>((Category c) =>
                          DropdownMenuItem<int>(value: c.id, child: Text(c.type)))
                      .toList(),
                  onChanged: (v) => setState(() => _categoryId = v),
                  validator: (v) => v == null ? 'Choose a category' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _remarkCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Remark',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: Text(
                    'Date: ${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(DateTime.now().year + 5),
                      );
                      if (picked != null) setState(() => _date = picked);
                    },
                    child: const Text('Change'),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<InputSource>(
                  initialValue: _source,
                  decoration: const InputDecoration(
                    labelText: 'Entry Method',
                    prefixIcon: Icon(Icons.input_outlined),
                  ),
                  items: InputSource.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _source = v);
                  },
                ),
                const SizedBox(height: 24),
                if (provider.personalError != null &&
                    widget.scope == ExpenseScope.personal)
                  AppErrorBanner(
                    message: provider.personalError!,
                    onDismiss: () => provider.clearError(
                      ExpenseScope.personal,
                      null,
                    ),
                  ),
                if (widget.scope == ExpenseScope.shared &&
                    provider.sharedErrors[widget.householdId ?? ''] != null)
                  AppErrorBanner(
                    message: provider.sharedErrors[widget.householdId ?? '']!,
                    onDismiss: () => provider.clearError(
                      ExpenseScope.shared,
                      widget.householdId,
                    ),
                  ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(editing ? 'Save Changes' : 'Save Expense'),
                ),
                const SizedBox(height: 8),
                if (!editing) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _openOcrCapture,
                          icon: const Icon(Icons.document_scanner_outlined),
                          label: const Text('Scan Receipt'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _openVoiceCapture,
                          icon: const Icon(Icons.mic_none_outlined),
                          label: const Text('Speak Expense'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _addToQueue,
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Add to Batch Queue'),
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

class _ScopeNote extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ScopeNote({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        border: Border.all(color: AppPalette.accent),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppPalette.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
