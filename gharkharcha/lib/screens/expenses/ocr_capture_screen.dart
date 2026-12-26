import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart';
import '../../providers/capture_provider.dart';
import '../../providers/expense_provider.dart';
import '../../services/text_preprocessor_service.dart';
import '../../theme/app_theme.dart';
import 'batch_expense_review_screen.dart';

class OcrCaptureScreen extends StatefulWidget {
  final ExpenseScope scope;
  final String? householdId;

  const OcrCaptureScreen({
    super.key,
    required this.scope,
    this.householdId,
  });

  @override
  State<OcrCaptureScreen> createState() => _OcrCaptureScreenState();
}

class _OcrCaptureScreenState extends State<OcrCaptureScreen> {
  @override
  void initState() {
    super.initState();
    final capture = context.read<CaptureProvider>();
    capture.clearErrors();
    capture.lastParsedItems = const [];
  }

  Future<void> _addParsedToQueue(CaptureProvider capture) async {
    final expenseProvider = context.read<ExpenseProvider>();
    final queued = capture.enqueueParsed(
      scope: widget.scope,
      householdId: widget.householdId,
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
    final items = capture.lastParsedItems;

    return Scaffold(
      appBar: AppBar(title: const Text('Scan Receipt')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (capture.ocrError != null)
              _CaptureBanner(
                message: capture.ocrError!,
                isError: true,
                onDismiss: capture.clearErrors,
              ),
            if (capture.notice != null)
              _CaptureBanner(
                message: capture.notice!,
                isError: false,
                onDismiss: capture.clearErrors,
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: capture.scanningReceipt
                        ? null
                        : () => capture.scanReceipt(fromCamera: true),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: capture.scanningReceipt
                        ? null
                        : () => capture.scanReceipt(fromCamera: false),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (capture.scanningReceipt)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!capture.scanningReceipt && items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: const [
                    Icon(Icons.document_scanner_outlined,
                        size: 56, color: AppPalette.textMuted),
                    SizedBox(height: 8),
                    Text(
                      'Scan a bill or receipt to fill the batch queue.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppPalette.textMuted),
                    ),
                  ],
                ),
              ),
            if (items.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Detected items'),
              ),
              ...items.asMap().entries.map(
                    (entry) => _ParsedItemCard(
                      index: entry.key,
                      item: entry.value,
                    ),
                  ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () => _addParsedToQueue(capture),
                icon: const Icon(Icons.playlist_add_check),
                label: Text('Add ${items.length} Item(s) to Batch'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ParsedItemCard extends StatelessWidget {
  final int index;
  final ParsedCaptureItem item;

  const _ParsedItemCard({required this.index, required this.item});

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
        title: Text(item.title.isEmpty ? 'Untitled item' : item.title),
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

class _CaptureBanner extends StatelessWidget {
  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  const _CaptureBanner({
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
