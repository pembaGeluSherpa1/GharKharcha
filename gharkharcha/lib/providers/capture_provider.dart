import 'package:flutter/foundation.dart' hide Category;

import '../models/expense_models.dart';
import '../providers/expense_provider.dart';
import '../services/ocr_expense_service.dart';
import '../services/text_preprocessor_service.dart';
import '../services/voice_expense_service.dart';

class CaptureProvider extends ChangeNotifier {
  final OcrExpenseService _ocr;
  final VoiceExpenseService _voice;

  bool scanningReceipt = false;
  bool listening = false;
  bool processingVoice = false;
  String? ocrError;
  String? voiceError;
  String? notice;
  String partialTranscript = '';
  String finalTranscript = '';
  List<ParsedCaptureItem> lastParsedItems = const [];
  bool sharedScopeHint = false;
  InputSource lastSource = InputSource.manual;

  CaptureProvider()
      : _ocr = OcrExpenseService(),
        _voice = VoiceExpenseService();

  void clearErrors() {
    ocrError = null;
    voiceError = null;
    notice = null;
    notifyListeners();
  }

  Future<void> scanReceipt({required bool fromCamera}) async {
    scanningReceipt = true;
    ocrError = null;
    notice = null;
    lastParsedItems = const [];
    notifyListeners();

    String? raw;
    try {
      raw = await _ocr.scanReceipt(fromCamera: fromCamera);
    } on OcrExpenseException catch (e) {
      ocrError = e.message;
      scanningReceipt = false;
      notifyListeners();
      return;
    } catch (_) {
      ocrError = 'The scan failed unexpectedly. Try again.';
      scanningReceipt = false;
      notifyListeners();
      return;
    }

    scanningReceipt = false;

    if (raw == null) {
      notice = 'Scan canceled.';
      notifyListeners();
      return;
    }
    if (raw.trim().isEmpty) {
      ocrError =
          'No readable text was found. Try better lighting or a clearer receipt.';
      notifyListeners();
      return;
    }

    final items = TextPreprocessorService.parseReceiptText(raw);
    lastParsedItems = items;
    lastSource = InputSource.ocr;
    if (items.isEmpty) {
      ocrError =
          'Only totals or header lines were detected. Add the items manually.';
    }
    notifyListeners();
  }

  Future<void> startListening() async {
    voiceError = null;
    notice = null;
    partialTranscript = '';
    finalTranscript = '';
    lastParsedItems = const [];
    notifyListeners();

    try {
      await _voice.start(
        onResult: (partial, isFinal) {
          if (isFinal) {
            finalTranscript = partial;
            listening = false;
          } else {
            partialTranscript = partial;
          }
          notifyListeners();
        },
      );
      listening = true;
    } on VoiceExpenseException catch (e) {
      voiceError = e.message;
      listening = false;
    } catch (_) {
      voiceError = 'Speech recognition is unavailable on this device.';
      listening = false;
    }
    notifyListeners();
  }

  Future<void> stopListening() async {
    await _voice.stop();
    listening = false;
    final transcript =
        finalTranscript.isNotEmpty ? finalTranscript : partialTranscript;
    finalTranscript = transcript;
    notifyListeners();
  }

  void parseTranscript() {
    processingVoice = true;
    notifyListeners();

    final transcript = finalTranscript.isNotEmpty
        ? finalTranscript
        : partialTranscript;

    if (transcript.trim().isEmpty) {
      voiceError =
          'Nothing was recognized. Hold the mic closer and speak again.';
      lastParsedItems = const [];
      processingVoice = false;
      notifyListeners();
      return;
    }

    final result = TextPreprocessorService.parseVoiceText(transcript);
    lastParsedItems = result.items;
    sharedScopeHint = result.sharedScopeHint;
    lastSource = InputSource.voice;
    processingVoice = false;
    notifyListeners();
  }

  int enqueueParsed({
    required ExpenseScope scope,
    String? householdId,
    bool honorSharedHint = false,
    required ExpenseProvider expenseProvider,
    required List<Category> categories,
  }) {
    final effectiveScope =
        honorSharedHint && sharedScopeHint ? ExpenseScope.shared : scope;
    final resolvedHousehold = effectiveScope == ExpenseScope.shared
        ? (householdId ?? '')
        : null;

    var queued = 0;
    final inputSource = lastSource;

    for (final item in lastParsedItems) {
      final categoryId = resolveCategory(item.categoryHint, categories) ??
          (categories.isNotEmpty ? categories.first.id : 0);
      final draft = ExpenseDraft(
        amount: item.amount,
        categoryId: categoryId,
        remark: item.title,
        expenseDate: DateTime.now(),
        inputSource: inputSource,
        scope: effectiveScope,
        householdId:
            effectiveScope == ExpenseScope.shared ? resolvedHousehold : null,
        error: item.needsReview
            ? 'Needs review: ${item.reviewReason.isEmpty ? 'verify details' : item.reviewReason}'
            : null,
      );
      expenseProvider.addDraft(draft);
      queued++;
    }

    return queued;
  }

  static int? resolveCategory(String hint, List<Category> categories) {
    if (hint.isEmpty) return null;
    for (final c in categories) {
      if (c.type.toLowerCase() == hint.toLowerCase()) return c.id;
    }
    for (final c in categories) {
      if (c.type.toLowerCase().contains(hint.toLowerCase())) return c.id;
    }
    return null;
  }

  @override
  void dispose() {
    _ocr.dispose();
    _voice.cancel();
    super.dispose();
  }
}
