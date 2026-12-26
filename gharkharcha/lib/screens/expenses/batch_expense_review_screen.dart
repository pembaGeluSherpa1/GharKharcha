import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart';
import '../../providers/expense_provider.dart';
import '../../theme/app_theme.dart';

class BatchExpenseReviewScreen extends StatefulWidget {
  const BatchExpenseReviewScreen({super.key});

  @override
  State<BatchExpenseReviewScreen> createState() =>
      _BatchExpenseReviewScreenState();
}

class _BatchExpenseReviewScreenState extends State<BatchExpenseReviewScreen> {
  Future<void> _submitAll(ExpenseProvider provider) async {
    final outcome = await provider.submitBatch();
    if (!mounted) return;

    final lines = <String>[
      'Submitted ${outcome.attempted} item${outcome.attempted == 1 ? '' : 's'}.',
      'Saved ${outcome.succeeded} successfully.',
      if (outcome.failureMessages.isNotEmpty)
        'Failed items stay in the queue for retry.',
    ];

    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(outcome.allSucceeded ? 'Batch Complete' : 'Batch Partially Saved'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...lines.map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(l),
                )),
            if (outcome.failureMessages.isNotEmpty) ...[
              const Divider(),
              const Text('Failures:',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              ...outcome.failureMessages.map((f) => Text(
                    f,
                    style: const TextStyle(color: AppPalette.error, fontSize: 12),
                  )),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );

    if (outcome.allSucceeded && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();
    final drafts = provider.drafts;

    return Scaffold(
      appBar: AppBar(title: const Text('Batch Review')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  const Icon(Icons.playlist_add_check, color: AppPalette.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Review queued items before submitting. Failed items remain here.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppPalette.textMuted,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: drafts.isEmpty
                  ? const Center(
                      child: Text(
                        'The batch queue is empty.',
                        style: TextStyle(color: AppPalette.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: drafts.length,
                      itemBuilder: (_, i) => _DraftCard(index: i),
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: provider.submittingBatch || drafts.isEmpty
                      ? null
                      : provider.clearDrafts,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('Clear'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: provider.submittingBatch || drafts.isEmpty
                      ? null
                      : () => _submitAll(provider),
                  icon: provider.submittingBatch
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.upload_file_outlined),
                  label: const Text('Submit Batch'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftCard extends StatefulWidget {
  final int index;

  const _DraftCard({required this.index});

  @override
  State<_DraftCard> createState() => _DraftCardState();
}

class _DraftCardState extends State<_DraftCard> {
  late TextEditingController _amount;
  late TextEditingController _remark;
  late int? _categoryId;
  late DateTime _date;
  late InputSource _source;

  @override
  void initState() {
    super.initState();
    final draft = context.read<ExpenseProvider>().drafts[widget.index];
    _amount = TextEditingController(
      text: draft.amount % 1 == 0
          ? draft.amount.toInt().toString()
          : draft.amount.toString(),
    );
    _remark = TextEditingController(text: draft.remark);
    _categoryId = draft.categoryId;
    _date = draft.expenseDate;
    _source = draft.inputSource;
  }

  @override
  void dispose() {
    _amount.dispose();
    _remark.dispose();
    super.dispose();
  }

  void _persist(ExpenseProvider provider, {String? error}) {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0 || _categoryId == null) return;
    final old = provider.drafts[widget.index];
    provider.updateDraft(
      widget.index,
      old.copyWith(
        amount: amount,
        categoryId: _categoryId,
        remark: _remark.text.trim(),
        expenseDate: _date,
        inputSource: _source,
        error: error,
        clearError: error == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();
    final draft = provider.drafts[widget.index];

    return Card(
      color: AppPalette.surface,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  draft.inputSource == InputSource.ocr
                      ? Icons.document_scanner_outlined
                      : draft.inputSource == InputSource.voice
                          ? Icons.mic_outlined
                          : Icons.edit_outlined,
                  color: draft.inputSource == InputSource.ocr ||
                          draft.inputSource == InputSource.voice
                      ? AppPalette.accentDark
                      : AppPalette.primary,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${draft.inputSource.label} · '
                    '${draft.scope == ExpenseScope.shared ? 'Shared · Household' : 'Personal'}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => provider.removeDraftAt(widget.index),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _amount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount (Rs.)',
                      isDense: true,
                    ),
                    onChanged: (_) => _persist(provider),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    initialValue: _categoryId,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: provider.categories
                        .map<DropdownMenuItem<int>>((Category c) =>
                            DropdownMenuItem<int>(
                              value: c.id,
                              child: Text(c.type, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _categoryId = v);
                      _persist(provider);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _remark,
              decoration: const InputDecoration(
                labelText: 'Remark',
                isDense: true,
              ),
              onChanged: (_) => _persist(provider),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<InputSource>(
                    initialValue: _source,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'Entry'),
                    items: InputSource.values
                        .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _source = v);
                      _persist(provider);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(DateTime.now().year + 5),
                    );
                    if (picked == null) return;
                    setState(() => _date = picked);
                    _persist(provider);
                  },
                  child: Text(
                    '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ],
            ),
            if (draft.error != null) ...[
              const SizedBox(height: 8),
              Text(
                draft.error!,
                style: const TextStyle(color: AppPalette.error, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
