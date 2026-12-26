import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart' show ExpenseScope;
import '../../models/household_models.dart';
import '../../models/insight_models.dart';
import '../../providers/household_provider.dart';
import '../../providers/insight_provider.dart';
import '../../theme/app_theme.dart';
import '../home/home_shell.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  ExpenseScope _scope = ExpenseScope.personal;
  String? _householdId;
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime(DateTime.now().year, DateTime.now().month,
      DateTime(DateTime.now().year, DateTime.now().month + 1, 0).day);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  InsightProvider _provider() => context.read<InsightProvider>();

  void _reload() {
    if (_scope == ExpenseScope.personal) {
      _provider().loadPersonal();
    } else if (_householdId != null) {
      _provider().loadShared(_householdId!);
    }
  }

  Future<void> _generate() async {
    final period = ForecastPeriod(start: _start, end: _end);
    final provider = _provider();
    final bool ok;
    if (_scope == ExpenseScope.personal) {
      ok = await provider.forecastPersonal(period);
    } else if (_householdId != null) {
      ok = await provider.forecastShared(_householdId!, period);
    } else {
      ok = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok
            ? 'Forecast generated.'
            : (_errorFor(provider) ?? 'Could not generate the forecast.')),
      ),
    );
  }

  String? _errorFor(InsightProvider provider) => _scope == ExpenseScope.personal
      ? provider.personalError
      : provider.sharedErrors[_householdId ?? ''];

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 5),
    );
    if (picked == null) return;
    setState(() {
      _start = picked;
      if (_end.isBefore(_start)) _end = _start;
    });
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end.isBefore(_start) ? _start : _end,
      firstDate: _start,
      lastDate: DateTime(DateTime.now().year + 5),
    );
    if (picked == null) return;
    setState(() => _end = picked);
  }

  @override
  Widget build(BuildContext context) {
    final insights = context.watch<InsightProvider>();
    final households = context.watch<HouseholdProvider>();
    final providerError = _errorFor(insights);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<ExpenseScope>(
                      segments: const [
                        ButtonSegment(
                          value: ExpenseScope.personal,
                          icon: Icon(Icons.person_outline),
                          label: Text('Personal'),
                        ),
                        ButtonSegment(
                          value: ExpenseScope.shared,
                          icon: Icon(Icons.home_work_outlined),
                          label: Text('Household'),
                        ),
                      ],
                      selected: {_scope},
                      onSelectionChanged: (selection) {
                        setState(() {
                          _scope = selection.first;
                          if (_scope == ExpenseScope.shared &&
                              _householdId == null &&
                              households.households.isNotEmpty) {
                            _householdId = households.households.first.guid;
                          }
                        });
                        _reload();
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (_scope == ExpenseScope.shared)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: DropdownButtonFormField<String>(
                  initialValue: _householdId,
                  decoration: const InputDecoration(
                    labelText: 'Household',
                    prefixIcon: Icon(Icons.home_work_outlined),
                  ),
                  items: households.households
                      .map((Household h) =>
                          DropdownMenuItem(value: h.guid, child: Text(h.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _householdId = v);
                    _reload();
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickStart,
                      icon: const Icon(Icons.event_outlined),
                      label: Text(_iso(_start)),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('to'),
                  ),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickEnd,
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(_iso(_end)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _busy(insights) ? null : _generate,
                  icon: _busy(insights)
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_graph_outlined),
                  label: const Text('Generate Forecast'),
                ),
              ),
            ),
            if (_end.isBefore(_start))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  'End date must be on or after the start date.',
                  style: const TextStyle(color: AppPalette.error, fontSize: 12),
                ),
              ),
            if (providerError != null)
              AppErrorBanner(
                message: providerError,
                onDismiss: () => insights.clearError(
                  _scope == ExpenseScope.personal,
                  _householdId,
                ),
                onRetry: _reload,
              ),
            Expanded(
              child: _body(insights),
            ),
          ],
        ),
      ),
    );
  }

  bool _busy(InsightProvider insights) => _scope == ExpenseScope.personal
      ? insights.forecastingPersonal || insights.loadingPersonal
      : (insights.forecastingShared[_householdId ?? ''] == true ||
          insights.loadingShared[_householdId ?? ''] == true);

  Widget _body(InsightProvider insights) {
    if (_scope == ExpenseScope.shared && _householdId == null) {
      return const _Empty(
        icon: Icons.home_work_outlined,
        message: 'Select a household to view shared insights.',
      );
    }

    if (_busy(insights)) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_scope == ExpenseScope.personal) {
      if (insights.personalInsights.isEmpty) {
        return const _Empty(
          icon: Icons.insights_outlined,
          message:
              'No insights yet. Generate a forecast for the selected period.',
        );
      }
      return _InsightList(
        insights: insights.personalInsights,
        summary: insights.personalSummary,
      );
    }

    final hhId = _householdId!;
    if (insights.sharedFor(hhId).isEmpty) {
      return const _Empty(
        icon: Icons.insights_outlined,
        message:
            'No shared insights yet. Generate a forecast for this household.',
      );
    }
    return _InsightList(
      insights: insights.sharedFor(hhId),
      summary: insights.summaryFor(hhId),
    );
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _InsightList extends StatelessWidget {
  final List<Insight> insights;
  final ForecastSummary? summary;

  const _InsightList({required this.insights, this.summary});

  @override
  Widget build(BuildContext context) {
    final overall = insights.where((i) => i.isOverall).toList();
    final categories = insights.where((i) => !i.isOverall).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        if (summary != null)
          Card(
            color: AppPalette.primary,
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Predicted Total · Rs. ${summary!.predictedTotal.toStringAsFixed(summary!.predictedTotal % 1 == 0 ? 0 : 2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    summary!.usesArtifact
                        ? 'ML model: ${summary!.modelVersion}'
                        : 'Baseline model: ${summary!.modelVersion}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ...overall.map((i) => InsightCard(insight: i, emphasized: true)),
        if (categories.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 10, 4, 4),
            child: Text(
              'Category Forecasts',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ...categories.map((i) => InsightCard(insight: i, emphasized: false)),
      ],
    );
  }
}

class InsightCard extends StatelessWidget {
  final Insight insight;
  final bool emphasized;

  const InsightCard({super.key, required this.insight, required this.emphasized});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppPalette.surface,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: emphasized ? AppPalette.accent : Colors.transparent,
          width: emphasized ? 1.4 : 0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InsightBadge(type: insight.type),
                const Spacer(),
                Text(
                  insight.usesArtifact ? 'ML model' : 'Baseline',
                  style: TextStyle(
                    fontSize: 11,
                    color: insight.usesArtifact
                        ? AppPalette.primary
                        : AppPalette.accentDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Rs. ${insight.predictedAmount.toStringAsFixed(insight.predictedAmount % 1 == 0 ? 0 : 2)}',
              style: TextStyle(
                fontSize: emphasized ? 20 : 16,
                fontWeight: FontWeight.w600,
                color: AppPalette.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              insight.message,
              style: const TextStyle(fontSize: 13, color: AppPalette.textDark),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  '${_iso(insight.periodStart)} to ${_iso(insight.periodEnd)}',
                  style:
                      const TextStyle(fontSize: 11, color: AppPalette.textMuted),
                ),
                Text(
                  insight.modelVersion,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppPalette.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class InsightBadge extends StatelessWidget {
  final InsightType type;

  const InsightBadge({super.key, required this.type});

  @override
  Widget build(BuildContext context) {
    late final Color background;
    late final Color foreground;
    late final IconData icon;

    switch (type) {
      case InsightType.budgetWarning:
        background = const Color(0xFFFCEDEC);
        foreground = AppPalette.error;
        icon = Icons.warning_amber_outlined;
        break;
      case InsightType.spendingSpike:
        background = const Color(0xFFFFF4E0);
        foreground = AppPalette.accentDark;
        icon = Icons.trending_up_outlined;
        break;
      case InsightType.highSpendingCategory:
        background = const Color(0xFFEDE7F6);
        foreground = const Color(0xFF5E35B1);
        icon = Icons.donut_small_outlined;
        break;
      case InsightType.budgetWithinLimit:
        background = const Color(0xFFE8F5E9);
        foreground = AppPalette.primary;
        icon = Icons.check_circle_outline;
        break;
      case InsightType.unknown:
        background = const Color(0xFFF1F3F2);
        foreground = AppPalette.textMuted;
        icon = Icons.info_outline;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: foreground),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            type.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String message;

  const _Empty({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 56, color: AppPalette.textMuted),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppPalette.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
