enum ExpenseScope { personal, shared }

extension ExpenseScopeWire on ExpenseScope {
  String get wire => name.toUpperCase();
}

enum InputSource { manual, voice, ocr }

extension InputSourceWire on InputSource {
  String get wire => name.toUpperCase();
  String get label {
    switch (this) {
      case InputSource.manual:
        return 'Manual';
      case InputSource.voice:
        return 'Voice';
      case InputSource.ocr:
        return 'Scanned';
    }
  }
}

class Category {
  final int id;
  final String type;

  const Category({required this.id, required this.type});

  factory Category.fromJson(Map<String, dynamic> json) =>
      Category(id: json['id'] as int, type: json['type'] as String);
}

class Expense {
  final int id;
  final double amount;
  final String? remark;
  final ExpenseScope scope;
  final InputSource inputSource;
  final DateTime expenseDate;
  final int categoryId;
  final String categoryType;
  final String? userId;
  final String? householdId;

  const Expense({
    required this.id,
    required this.amount,
    required this.remark,
    required this.scope,
    required this.inputSource,
    required this.expenseDate,
    required this.categoryId,
    required this.categoryType,
    required this.userId,
    required this.householdId,
  });

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: json['id'] as int,
        amount: (json['amount'] as num).toDouble(),
        remark: json['remark'] as String?,
        scope: (json['scope'] as String) == 'SHARED'
            ? ExpenseScope.shared
            : ExpenseScope.personal,
        inputSource: InputSource.values.firstWhere(
          (s) => s.wire == (json['input_source'] as String),
          orElse: () => InputSource.manual,
        ),
        expenseDate: DateTime.parse(json['expense_date'] as String),
        categoryId: json['category_id'] as int,
        categoryType: (json['category'] as Map<String, dynamic>)['type'] as String? ?? '',
        userId: json['user_id'] as String?,
        householdId: json['household_id'] as String?,
      );
}

class ExpenseDraft {
  final double amount;
  final int categoryId;
  final String remark;
  final DateTime expenseDate;
  final InputSource inputSource;
  final ExpenseScope scope;
  final String? householdId;
  final String? error;

  const ExpenseDraft({
    required this.amount,
    required this.categoryId,
    required this.remark,
    required this.expenseDate,
    required this.inputSource,
    required this.scope,
    this.householdId,
    this.error,
  });

  ExpenseDraft copyWith({
    double? amount,
    int? categoryId,
    String? remark,
    DateTime? expenseDate,
    InputSource? inputSource,
    ExpenseScope? scope,
    String? householdId,
    String? error,
    bool clearError = false,
  }) =>
      ExpenseDraft(
        amount: amount ?? this.amount,
        categoryId: categoryId ?? this.categoryId,
        remark: remark ?? this.remark,
        expenseDate: expenseDate ?? this.expenseDate,
        inputSource: inputSource ?? this.inputSource,
        scope: scope ?? this.scope,
        householdId: householdId ?? this.householdId,
        error: clearError ? null : (error ?? this.error),
      );
}

class ExpenseFilter {
  final int? categoryId;
  final DateTime? fromDate;
  final DateTime? toDate;
  final InputSource? inputSource;
  final String? userId;
  final int limit;
  final int offset;

  const ExpenseFilter({
    this.categoryId,
    this.fromDate,
    this.toDate,
    this.inputSource,
    this.userId,
    this.limit = 100,
    this.offset = 0,
  });

  ExpenseFilter copyWith({
    int? categoryId,
    DateTime? fromDate,
    DateTime? toDate,
    InputSource? inputSource,
    String? userId,
    int? limit,
    int? offset,
    bool clearCategory = false,
    bool clearFrom = false,
    bool clearTo = false,
    bool clearSource = false,
    bool clearUser = false,
  }) =>
      ExpenseFilter(
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        fromDate: clearFrom ? null : (fromDate ?? this.fromDate),
        toDate: clearTo ? null : (toDate ?? this.toDate),
        inputSource: clearSource ? null : (inputSource ?? this.inputSource),
        userId: clearUser ? null : (userId ?? this.userId),
        limit: limit ?? this.limit,
        offset: offset ?? this.offset,
      );

  Map<String, String> toQuery({required ExpenseScope scope}) {
    final q = <String, String>{};
    if (categoryId != null) q['category_id'] = categoryId.toString();
    if (fromDate != null) q['from_date'] = _isoDate(fromDate!);
    if (toDate != null) q['to_date'] = _isoDate(toDate!);
    if (inputSource != null) q['input_source'] = inputSource!.wire;
    if (scope == ExpenseScope.shared && userId != null) q['user_id'] = userId!;
    q['limit'] = limit.toString();
    q['offset'] = offset.toString();
    return q;
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class BatchOutcome {
  final int attempted;
  final int succeeded;
  final List<String> failureMessages;

  const BatchOutcome({
    required this.attempted,
    required this.succeeded,
    required this.failureMessages,
  });

  bool get allSucceeded => failureMessages.isEmpty;
}
