import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/expense_provider.dart';
import '../../theme/app_theme.dart';
import '../expenses/batch_expense_review_screen.dart';
import '../expenses/expense_form_screen.dart';
import '../households/households_screen.dart';
import '../insights/insights_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
          title: const Text('GharKharcha'),
          actions: [
            IconButton(
              tooltip: 'Batch queue',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const BatchExpenseReviewScreen()),
              ),
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.playlist_add_check),
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Consumer<ExpenseProvider>(
                      builder: (_, expense, _) {
                        if (expense.draftCount == 0) return const SizedBox.shrink();
                        return CircleAvatar(
                          radius: 8,
                          backgroundColor: AppPalette.error,
                          child: Text(
                            '${expense.draftCount}',
                            style: const TextStyle(fontSize: 10, color: Colors.white),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout),
              onPressed: () => context.read<AuthProvider>().logout(),
            ),
          ],
        ),
        body: IndexedStack(
          index: _tab,
          children: const [
            PersonalExpensesView(),
            HouseholdsScreen(),
            InsightsScreen(),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _tab,
          onTap: (i) => setState(() => _tab = i),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.account_balance_wallet_outlined),
              activeIcon: Icon(Icons.account_balance_wallet),
              label: 'Personal',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.home_work_outlined),
              activeIcon: Icon(Icons.home_work),
              label: 'Households',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.insights_outlined),
              activeIcon: Icon(Icons.insights),
              label: 'Insights',
            ),
          ],
        ),
        floatingActionButton: _tab == 0
            ? FloatingActionButton.extended(
                backgroundColor: AppPalette.accent,
                foregroundColor: Colors.white,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ExpenseFormScreen(scope: ExpenseScope.personal),
                  ),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add Expense'),
              )
            : null,
    );
  }
}

class PersonalExpensesView extends StatelessWidget {
  const PersonalExpensesView({super.key});

  @override
  Widget build(BuildContext context) {
    final expense = context.watch<ExpenseProvider>();

    if (expense.loadingCategories && expense.loadingPersonal) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        if (expense.personalError != null)
          AppErrorBanner(
            message: expense.personalError!,
            onDismiss: () =>
                expense.clearError(ExpenseScope.personal, null),
            onRetry: expense.loadPersonal,
          ),
        ExpenseFilterBar(
          scope: ExpenseScope.personal,
          householdId: null,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => expense.loadPersonal(),
            child: expense.loadingPersonal
                ? const Center(child: CircularProgressIndicator())
                : expense.personalExpenses.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 120),
                          Icon(Icons.receipt_long_outlined,
                              size: 56, color: AppPalette.textMuted),
                          SizedBox(height: 8),
                          Center(
                            child: Text(
                              'No personal expenses yet.',
                              style: TextStyle(color: AppPalette.textMuted),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        itemCount: expense.personalExpenses.length,
                        itemBuilder: (_, i) {
                          final e = expense.personalExpenses[i];
                          return ExpenseListTile(
                            expense: e,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ExpenseFormScreen(
                                  scope: ExpenseScope.personal,
                                  existing: e,
                                ),
                              ),
                            ),
                            onDelete: () => _confirmDelete(context, expense, e),
                          );
                        },
                      ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, ExpenseProvider provider, Expense expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text('This personal expense will be removed permanently.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await provider.deleteExpense(
      ExpenseScope.personal,
      expense.id,
      null,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Expense deleted.' : (provider.personalError ?? 'Delete failed.'))),
    );
  }
}

class ExpenseListTile extends StatelessWidget {
  final Expense expense;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const ExpenseListTile({
    super.key,
    required this.expense,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppPalette.surface,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppPalette.primary.withValues(alpha: 0.1),
          child: Text(
            expense.categoryType.isNotEmpty ? expense.categoryType[0] : '?',
            style: const TextStyle(color: AppPalette.primary),
          ),
        ),
        title: Text(
          expense.remark == null || expense.remark!.isEmpty
              ? expense.categoryType
              : expense.remark!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${expense.categoryType} · '
          '${expense.expenseDate.year}-${expense.expenseDate.month.toString().padLeft(2, '0')}-${expense.expenseDate.day.toString().padLeft(2, '0')} · '
          '${expense.inputSource.label}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Rs. ${expense.amount.toStringAsFixed(expense.amount % 1 == 0 ? 0 : 2)}',
              style: const TextStyle(
                color: AppPalette.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: AppPalette.error),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class ExpenseFilterBar extends StatelessWidget {
  final ExpenseScope scope;
  final String? householdId;

  const ExpenseFilterBar({
    super.key,
    required this.scope,
    this.householdId,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();
    final filter = scope == ExpenseScope.personal
        ? provider.personalFilter
        : provider.filterFor(householdId ?? '');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int?>(
              initialValue: filter.categoryId,
              decoration: const InputDecoration(
                labelText: 'Category',
                isDense: true,
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('All categories')),
                ...provider.categories
                    .map((Category c) =>
                        DropdownMenuItem(value: c.id, child: Text(c.type))),
              ],
              onChanged: (v) => _apply(
                context,
                provider,
                filter.copyWith(categoryId: v, clearCategory: v == null),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<InputSource?>(
              initialValue: filter.inputSource,
              decoration: const InputDecoration(
                labelText: 'Entry',
                isDense: true,
                prefixIcon: Icon(Icons.input_outlined),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('Any entry')),
                ...InputSource.values
                    .map((s) => DropdownMenuItem(value: s, child: Text(s.label))),
              ],
              onChanged: (v) => _apply(
                context,
                provider,
                filter.copyWith(inputSource: v, clearSource: v == null),
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            tooltip: 'Date range',
            icon: const Icon(Icons.date_range),
            onPressed: () => _pickRange(context, provider, filter),
          ),
        ],
      ),
    );
  }

  void _apply(
      BuildContext context, ExpenseProvider provider, ExpenseFilter next) {
    if (scope == ExpenseScope.personal) {
      provider.updatePersonalFilter(next);
    } else if (householdId != null) {
      provider.updateSharedFilter(householdId!, next);
    }
  }

  Future<void> _pickRange(BuildContext context, ExpenseProvider provider,
      ExpenseFilter filter) async {
    final now = DateTime.now();
    final from = await showDatePicker(
      context: context,
      initialDate: filter.fromDate ?? DateTime(now.year, now.month, 1),
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
    );
    if (from == null || !context.mounted) return;
    final to = await showDatePicker(
      context: context,
      initialDate: filter.toDate ?? now,
      firstDate: from,
      lastDate: DateTime(now.year + 5),
    );
    if (to == null) return;
    if (!context.mounted) return;
    _apply(
      context,
      provider,
      filter.copyWith(fromDate: from, toDate: to),
    );
  }
}

class AppErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;
  final VoidCallback? onRetry;

  const AppErrorBanner({
    super.key,
    required this.message,
    required this.onDismiss,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFCEDEC),
        border: Border.all(color: AppPalette.error),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppPalette.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: const TextStyle(color: AppPalette.error, fontSize: 13)),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          InkWell(
            onTap: onDismiss,
            child: const Icon(Icons.close, size: 16, color: AppPalette.error),
          ),
        ],
      ),
    );
  }
}
