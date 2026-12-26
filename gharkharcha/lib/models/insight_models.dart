enum InsightType {
  budgetWarning,
  spendingSpike,
  highSpendingCategory,
  budgetWithinLimit,
  unknown,
}

extension InsightTypeWire on InsightType {
  String get wire {
    switch (this) {
      case InsightType.budgetWarning:
        return 'BUDGET_WARNING';
      case InsightType.spendingSpike:
        return 'SPENDING_SPIKE';
      case InsightType.highSpendingCategory:
        return 'HIGH_SPENDING_CATEGORY';
      case InsightType.budgetWithinLimit:
        return 'BUDGET_WITHIN_LIMIT';
      case InsightType.unknown:
        return 'UNKNOWN';
    }
  }

  String get label {
    switch (this) {
      case InsightType.budgetWarning:
        return 'Budget Warning';
      case InsightType.spendingSpike:
        return 'Spending Spike';
      case InsightType.highSpendingCategory:
        return 'High Spending Category';
      case InsightType.budgetWithinLimit:
        return 'Within Budget';
      case InsightType.unknown:
        return 'Insight';
    }
  }

  static InsightType fromWire(String? wire) {
    switch (wire) {
      case 'BUDGET_WARNING':
        return InsightType.budgetWarning;
      case 'SPENDING_SPIKE':
        return InsightType.spendingSpike;
      case 'HIGH_SPENDING_CATEGORY':
        return InsightType.highSpendingCategory;
      case 'BUDGET_WITHIN_LIMIT':
        return InsightType.budgetWithinLimit;
      default:
        return InsightType.unknown;
    }
  }
}

class Insight {
  final int id;
  final InsightType type;
  final String message;
  final double predictedAmount;
  final DateTime periodStart;
  final DateTime periodEnd;
  final String modelVersion;
  final String scope;
  final int? categoryId;
  final String? categoryType;

  const Insight({
    required this.id,
    required this.type,
    required this.message,
    required this.predictedAmount,
    required this.periodStart,
    required this.periodEnd,
    required this.modelVersion,
    required this.scope,
    required this.categoryId,
    required this.categoryType,
  });

  bool get isOverall => categoryId == null;

  bool get usesArtifact =>
      modelVersion == 'rf-pkl-v1' || modelVersion == 'rf_v1';

  factory Insight.fromJson(Map<String, dynamic> json) => Insight(
        id: json['id'] as int,
        type: InsightTypeWire.fromWire(json['insight_type'] as String?),
        message: json['message'] as String? ?? '',
        predictedAmount: ((json['predicted_amount'] ?? 0) as num).toDouble(),
        periodStart: DateTime.parse(json['period_start'] as String),
        periodEnd: DateTime.parse(json['period_end'] as String),
        modelVersion: json['model_version'] as String? ?? '',
        scope: json['scope'] as String? ?? 'PERSONAL',
        categoryId: json['category_id'] as int?,
        categoryType: json['category'] == null
            ? null
            : (json['category'] as Map<String, dynamic>)['type'] as String?,
      );
}

class ForecastSummary {
  final String scope;
  final DateTime periodStart;
  final DateTime periodEnd;
  final String modelVersion;
  final double predictedTotal;
  final List<Insight> insights;

  const ForecastSummary({
    required this.scope,
    required this.periodStart,
    required this.periodEnd,
    required this.modelVersion,
    required this.predictedTotal,
    required this.insights,
  });

  Insight? get overall =>
      insights.firstWhere((i) => i.isOverall, orElse: () => insights.first);

  List<Insight> get categoryInsights =>
      insights.where((i) => !i.isOverall).toList();

  bool get usesArtifact =>
      modelVersion == 'rf-pkl-v1' || modelVersion == 'rf_v1';

  factory ForecastSummary.fromJson(Map<String, dynamic> json) =>
      ForecastSummary(
        scope: json['scope'] as String? ?? 'PERSONAL',
        periodStart: DateTime.parse(json['period_start'] as String),
        periodEnd: DateTime.parse(json['period_end'] as String),
        modelVersion: json['model_version'] as String? ?? '',
        predictedTotal: ((json['predicted_total'] ?? 0) as num).toDouble(),
        insights: (json['insights'] as List? ?? [])
            .map((e) => Insight.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ForecastPeriod {
  final DateTime start;
  final DateTime end;

  const ForecastPeriod({required this.start, required this.end});

  bool get isValid => !end.isBefore(start);

  String get startIso =>
      '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';

  String get endIso =>
      '${end.year.toString().padLeft(4, '0')}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
}
