class ParsedCaptureItem {
  final String title;
  final double amount;
  final String categoryHint;
  final bool needsReview;
  final String reviewReason;

  const ParsedCaptureItem({
    required this.title,
    required this.amount,
    required this.categoryHint,
    this.needsReview = false,
    this.reviewReason = '',
  });
}

class VoiceParseResult {
  final List<ParsedCaptureItem> items;
  final bool sharedScopeHint;

  const VoiceParseResult({required this.items, required this.sharedScopeHint});
}

class TextPreprocessorService {
  static const Map<String, int> _numberWords = {
    'zero': 0,
    'one': 1,
    'ek': 1,
    'two': 2,
    'dui': 2,
    'three': 3,
    'tin': 3,
    'four': 4,
    'char': 4,
    'five': 5,
    'panch': 5,
    'six': 6,
    'chha': 6,
    'seven': 7,
    'saat': 7,
    'eight': 8,
    'aath': 8,
    'nine': 9,
    'nau': 9,
    'ten': 10,
    'das': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
    'twenty': 20,
    'bis': 20,
    'thirty': 30,
    'tis': 30,
    'tiss': 30,
    'forty': 40,
    'chalis': 40,
    'fifty': 50,
    'pachas': 50,
    'sixty': 60,
    'sathi': 60,
    'seventy': 70,
    'sattari': 70,
    'eighty': 80,
    'asi': 80,
    'ninety': 90,
    'nabbe': 90,
    'hundred': 100,
    'saya': 100,
    'thousand': 1000,
    'hajar': 1000,
    'lakh': 100000,
  };

  static const Set<String> _currencyWords = {
    'rs',
    'rs.',
    'npr',
    'rupee',
    'rupees',
    'rupiya',
    'rupiyaa',
    '₹',
    'रु',
  };

  static const List<String> _receiptNoiseKeywords = [
    'subtotal',
    'sub total',
    'total',
    'grand total',
    'vat',
    'tax',
    'tin no',
    'pan no',
    'invoice',
    'bill no',
    'receipt',
    'thank',
    'change',
    'cash',
    'tender',
    'discount',
    'date',
    'phone',
    'tel',
    'address',
    'customer',
    'cashier',
    'terminal',
    'qty',
    'quantity',
    'no.',
    'www.',
  ];

  static const Map<String, String> _categoryHints = {
    'aalu': 'Food',
    'khaja': 'Food',
    'food': 'Food',
    'lunch': 'Food',
    'dinner': 'Food',
    'breakfast': 'Food',
    'restaurant': 'Food',
    'sabji': 'Groceries',
    'grocery': 'Groceries',
    'masala': 'Groceries',
    'dal': 'Groceries',
    'chamal': 'Groceries',
    'bhat': 'Groceries',
    'saman': 'Groceries',
    'bus': 'Transportation',
    'taxi': 'Transportation',
    'pathao': 'Transportation',
    'petrol': 'Transportation',
    'fuel': 'Transportation',
    'transport': 'Transportation',
    'bijuli': 'Utilities',
    'electricity': 'Utilities',
    'water': 'Utilities',
    'pani': 'Utilities',
    'internet': 'Utilities',
    'wifi': 'Utilities',
    'rent': 'Utilities',
    'bhada': 'Utilities',
    'movie': 'Entertainment',
    'cinema': 'Entertainment',
    'game': 'Entertainment',
    'netflix': 'Entertainment',
    'entertainment': 'Entertainment',
    'school': 'Education',
    'college': 'Education',
    'fee': 'Education',
    'tuition': 'Education',
    'book': 'Education',
    'medicine': 'Healthcare',
    'hospital': 'Healthcare',
    'doctor': 'Healthcare',
    'pharmacy': 'Healthcare',
    'health': 'Healthcare',
    'kapada': 'Shopping',
    'clothes': 'Shopping',
    'dress': 'Shopping',
    'shopping': 'Shopping',
    'gold': 'Assets',
    'land': 'Assets',
    'furniture': 'Assets',
    'asset': 'Assets',
  };

  static String normalizeText(String raw) => raw
      .replaceAll('\u00a0', ' ')
      .replaceAll('रु', ' ')
      .replaceAll('₹', ' ')
      .replaceAll(
        RegExp(r'\b(?:rs\.?|npr)\b', caseSensitive: false),
        ' ',
      )
      .replaceAll(
        RegExp(r'\b(?:rupees?|rupiyaa?)\b', caseSensitive: false),
        ' ',
      )
      .replaceAll(',', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static List<ParsedCaptureItem> parseReceiptText(String rawText) {
    final items = <ParsedCaptureItem>[];
    final lines = rawText
        .split(RegExp(r'[\n\r]+'))
        .map((l) => normalizeText(l))
        .where((l) => l.isNotEmpty)
        .toList();

    for (final line in lines) {
      final lower = line.toLowerCase();
      final isNoise = _receiptNoiseKeywords.any(lower.contains);
      if (isNoise) continue;

      final numberMatches =
          RegExp(r'\d+(?:\.\d{1,2})?').allMatches(line).toList();
      if (numberMatches.isEmpty) {
        if (_hasLetters(line)) {
          items.add(ParsedCaptureItem(
            title: line,
            amount: 0,
            categoryHint: hintFor(line),
            needsReview: true,
            reviewReason: 'No amount detected',
          ));
        }
        continue;
      }

      if (numberMatches.length > 2) {
        items.add(ParsedCaptureItem(
          title: line,
          amount: 0,
          categoryHint: hintFor(line),
          needsReview: true,
          reviewReason: 'Ambiguous amounts on line',
        ));
        continue;
      }

      final match = numberMatches.last;
      final amount = double.tryParse(match.group(0)!) ?? 0;
      final title = normalizeText(
              line.substring(0, match.start) + line.substring(match.end))
          .trim();
      final cleanedTitle = _stripCurrency(title);

      if (amount <= 0 || !_hasLetters(cleanedTitle)) {
        items.add(ParsedCaptureItem(
          title: _hasLetters(cleanedTitle) ? cleanedTitle : line,
          amount: amount,
          categoryHint: hintFor(line),
          needsReview: true,
          reviewReason: amount <= 0 ? 'Invalid amount' : 'Missing item title',
        ));
        continue;
      }

      items.add(ParsedCaptureItem(
        title: cleanedTitle,
        amount: amount,
        categoryHint: hintFor(line),
      ));
    }

    return items;
  }

  static VoiceParseResult parseVoiceText(String transcript) {
    final normalized = normalizeText(transcript)
        .replaceAll('.', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final sharedHint = RegExp(
      r'\b(ghar|household|shared|sabai|hamro)\b',
      caseSensitive: false,
    ).hasMatch(normalized);

    final segments = normalized
        .split(
          RegExp(
            r',|;|\band\b|\bra\b|\bani\b|\bplus\b|\n',
            caseSensitive: false,
          ),
        )
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final items = <ParsedCaptureItem>[];
    for (final segment in segments) {
      final parsed = _parseVoiceSegment(segment);
      if (parsed != null) items.add(parsed);
    }

    if (items.isEmpty && normalized.isNotEmpty) {
      items.add(const ParsedCaptureItem(
        title: 'Voice entry',
        amount: 0,
        categoryHint: '',
        needsReview: true,
        reviewReason: 'Could not detect an amount',
      ));
    }

    return VoiceParseResult(items: items, sharedScopeHint: sharedHint);
  }

  static ParsedCaptureItem? _parseVoiceSegment(String segment) {
    final tokens = segment
        .split(RegExp(r'[\s/]+'))
        .map((t) => t.toLowerCase().trim())
        .where((t) => t.isNotEmpty)
        .toList();

    var current = 0;
    var total = 0;
    var sawNumber = false;
    final titleTokens = <String>[];

    for (final token in tokens) {
      final digit = int.tryParse(token);
      if (digit != null) {
        if (digit >= 100) {
          current = (current == 0 ? 1 : current) * digit;
        } else {
          current += digit;
        }
        sawNumber = true;
        continue;
      }
      if (_currencyWords.contains(token)) continue;
      final word = _numberWords[token];
      if (word != null) {
        if (word >= 100) {
          current = (current == 0 ? 1 : current) * word;
        } else {
          current += word;
        }
        sawNumber = true;
        continue;
      }
      titleTokens.add(token);
    }
    total = current;

    final title = titleTokens.join(' ').trim();
    if (!sawNumber) {
      if (title.isEmpty) return null;
      return ParsedCaptureItem(
        title: title,
        amount: 0,
        categoryHint: hintFor(segment),
        needsReview: true,
        reviewReason: 'No amount detected',
      );
    }

    return ParsedCaptureItem(
      title: title.isEmpty ? 'Voice entry' : title,
      amount: total.toDouble(),
      categoryHint: hintFor(segment),
      needsReview: total <= 0,
      reviewReason: total <= 0 ? 'Amount sounded like zero' : '',
    );
  }

  static String hintFor(String text) {
    final lower = text.toLowerCase();
    for (final entry in _categoryHints.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return '';
  }

  static bool _hasLetters(String s) => RegExp(r'[A-Za-z\u0900-\u097F]').hasMatch(s);

  static String _stripCurrency(String s) => normalizeText(s).trim();
}
