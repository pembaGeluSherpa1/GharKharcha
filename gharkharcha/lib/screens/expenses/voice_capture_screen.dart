import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart';
import '../../providers/capture_provider.dart';
import '../../providers/expense_provider.dart';
import '../../services/text_preprocessor_service.dart';
import '../../theme/app_theme.dart';
import 'batch_expense_review_screen.dart';

class VoiceCaptureScreen extends StatefulWidget {
  final ExpenseScope scope;
  final String? householdId;

  const VoiceCaptureScreen({
    super.key,
    required this.scope,
    this.householdId,
  });

  @override
  State<VoiceCaptureScreen> createState() => _VoiceCaptureScreenState();
}

class _VoiceCaptureScreenState extends State<VoiceCaptureScreen> {
  bool _parsed = false;

  @override
  void initState() {
    super.initState();
    final capture = context.read<CaptureProvider>();
    capture.clearErrors();
    capture.partialTranscript = '';
    capture.finalTranscript = '';
    capture.lastParsedItems = const [];
  }

  Future<void> _toggleMic(CaptureProvider capture) async {
    if (capture.listening) {
      await capture.stopListening();
      capture.parseTranscript();
      setState(() => _parsed = true);
    } else {
      setState(() => _parsed = false);
      await capture.startListening();
    }
  }

  Future<void> _addParsedToQueue(CaptureProvider capture) async {
    if (!_parsed) {
      capture.parseTranscript();
      setState(() => _parsed = true);
      return;
    }
    final expenseProvider = context.read<ExpenseProvider>();
    final queued = capture.enqueueParsed(
      scope: widget.scope,
      householdId: widget.householdId,
      honorSharedHint: true,
      expenseProvider: expenseProvider,
      categories: expenseProvider.categories,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$queued item(s) added to the batch queue.')),
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const BatchExpenseReviewScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final capture = context.watch<CaptureProvider>();
    final transcript = capture.listening
        ? capture.partialTranscript
        : (capture.finalTranscript.isNotEmpty
            ? capture.finalTranscript
            : capture.partialTranscript);
    final items = capture.lastParsedItems;

    return Scaffold(
      appBar: AppBar(title: const Text('Speak Expense')),
      body: SafeArea(
        child: Column(
          children: [
            if (capture.voiceError != null)
              _VoiceBanner(
                message: capture.voiceError!,
                isError: true,
                onDismiss: capture.clearErrors,
              ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    capture.listening
                        ? 'Listening… speak items separated by "ra" or "and".'
                        : 'Tap the mic and describe your expenses.',
                    style: const TextStyle(color: AppPalette.textMuted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppPalette.surface,
                      border: Border.all(color: AppPalette.accent),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      transcript.isEmpty
                          ? 'Transcript will appear here.'
                          : transcript,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  if (capture.processingVoice)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('Parsed draft items'),
                    ...items.asMap().entries.map(
                          (entry) => _ParsedVoiceItem(
                            index: entry.key,
                            item: entry.value,
                          ),
                        ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: FloatingActionButton.extended(
                      backgroundColor: capture.listening
                          ? AppPalette.error
                          : AppPalette.accent,
                      foregroundColor: Colors.white,
                      onPressed: () => _toggleMic(capture),
                      icon: Icon(
                        capture.listening ? Icons.stop : Icons.mic,
                        color: Colors.white,
                      ),
                      label: Text(capture.listening ? 'Stop' : 'Record'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: capture.listening || capture.processingVoice
                      ? null
                      : () => _addParsedToQueue(capture),
                  icon: const Icon(Icons.playlist_add_check),
                  label: Text(_parsed
                      ? 'Add ${items.length} Item(s) to Batch'
                      : 'Parse Transcript'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParsedVoiceItem extends StatelessWidget {
  final int index;
  final ParsedCaptureItem item;

  const _ParsedVoiceItem({required this.index, required this.item});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppPalette.surface,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppPalette.primary.withValues(alpha: 0.1),
          child: Text('${index + 1}',
              style: const TextStyle(color: AppPalette.primary)),
        ),
        title: Text(item.title.isEmpty ? 'Voice entry' : item.title),
        subtitle: Text(
          item.categoryHint.isEmpty
              ? 'No category hint'
              : 'Hint: ${item.categoryHint}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              item.amount > 0
                  ? 'Rs. ${item.amount.toStringAsFixed(item.amount % 1 == 0 ? 0 : 2)}'
                  : 'No amount',
              style: const TextStyle(
                color: AppPalette.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (item.needsReview)
              const Text(
                'Needs review',
                style: TextStyle(color: AppPalette.error, fontSize: 11),
              ),
          ],
        ),
      ),
    );
  }
}

class _VoiceBanner extends StatelessWidget {
  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  const _VoiceBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppPalette.error : AppPalette.primary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFCEDEC) : const Color(0xFFE8F5E9),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: TextStyle(color: color, fontSize: 13)),
          ),
          InkWell(
            onTap: onDismiss,
            child: Icon(Icons.close, size: 16, color: color),
          ),
        ],
      ),
    );
  }
}
