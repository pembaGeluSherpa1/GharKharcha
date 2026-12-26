import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/expense_models.dart';
import '../../models/household_models.dart';
import '../../providers/expense_provider.dart';
import '../../providers/household_provider.dart';
import '../../theme/app_theme.dart';
import '../expenses/expense_form_screen.dart';
import '../home/home_shell.dart';

class HouseholdsScreen extends StatelessWidget {
  const HouseholdsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HouseholdProvider>();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (provider.error != null)
              AppErrorBanner(
                message: provider.error!,
                onDismiss: provider.clearError,
                onRetry: provider.loadAll,
              ),
            Expanded(
              child: provider.loading
                  ? const Center(child: CircularProgressIndicator())
                  : provider.households.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Icon(Icons.home_work_outlined,
                                size: 56, color: AppPalette.textMuted),
                            SizedBox(height: 8),
                            Center(
                              child: Text(
                                'You have no households yet.',
                                style: TextStyle(color: AppPalette.textMuted),
                              ),
                            ),
                          ],
                        )
                      : RefreshIndicator(
                          onRefresh: provider.loadAll,
                          child: ListView.builder(
                            itemCount: provider.households.length,
                            itemBuilder: (_, i) {
                              final hh = provider.households[i];
                              return Card(
                                color: AppPalette.surface,
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 4),
                                child: ListTile(
                                  leading: const Icon(Icons.home_work_outlined,
                                      color: AppPalette.primary),
                                  title: Text(hh.name),
                                  subtitle: const Text('Shared household'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          HouseholdDetailScreen(household: hh),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppPalette.accent,
        foregroundColor: Colors.white,
        onPressed: () => _showCreateDialog(context, provider),
        icon: const Icon(Icons.add_home_outlined),
        label: const Text('New Household'),
      ),
    );
  }

  Future<void> _showCreateDialog(
      BuildContext context, HouseholdProvider provider) async {
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Create Household'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Household name',
            prefixIcon: Icon(Icons.home_work_outlined),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    final created = await provider.createHousehold(nameCtrl.text.trim());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(created ? 'Household created.' : (provider.error ?? 'Creation failed.'))),
    );
  }
}

class HouseholdDetailScreen extends StatefulWidget {
  final Household household;

  const HouseholdDetailScreen({super.key, required this.household});

  @override
  State<HouseholdDetailScreen> createState() => _HouseholdDetailScreenState();
}

class _HouseholdDetailScreenState extends State<HouseholdDetailScreen> {
  @override
  void initState() {
    super.initState();
    final households = context.read<HouseholdProvider>();
    final expenses = context.read<ExpenseProvider>();
    households.loadMembers(widget.household.guid);
    expenses.loadShared(widget.household.guid);
  }

  Future<void> _confirmDeleteExpense(
      BuildContext context, ExpenseProvider provider, Expense expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete shared expense?'),
        content: const Text('This household expense will be removed permanently.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await provider.deleteExpense(
      ExpenseScope.shared,
      expense.id,
      widget.household.guid,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Shared expense deleted.'
              : (provider.sharedErrors[widget.household.guid] ?? 'Delete failed.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final households = context.watch<HouseholdProvider>();
    final expenses = context.watch<ExpenseProvider>();
    final hhId = widget.household.guid;
    final memberError = households.memberErrors[hhId];
    final expenseError = expenses.sharedErrors[hhId];
    final shared = expenses.sharedFor(hhId);
    final loadingShared = expenses.loadingShared[hhId] == true;

    return Scaffold(
      appBar: AppBar(title: Text(widget.household.name)),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppPalette.accent,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ExpenseFormScreen(
              scope: ExpenseScope.shared,
              householdId: hhId,
            ),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Shared Expense'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 80),
          children: [
            if (memberError != null)
              AppErrorBanner(
                message: memberError,
                onDismiss: () => households.clearMemberError(hhId),
                onRetry: () => households.loadMembers(hhId),
              ),
            if (expenseError != null)
              AppErrorBanner(
                message: expenseError,
                onDismiss: () => expenses.clearError(ExpenseScope.shared, hhId),
                onRetry: () => expenses.loadShared(hhId),
              ),
            const _SectionHeader(title: 'Members', icon: Icons.people_outline),
            if (households.loadingMembers[hhId] == true)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ...households.membersFor(hhId).map(
                    (m) => _MemberTile(
                      member: m,
                      householdId: hhId,
                    ),
                  ),
            const SizedBox(height: 8),
            const _SectionHeader(
                title: 'Shared Expenses', icon: Icons.receipt_long_outlined),
            ExpenseFilterBar(scope: ExpenseScope.shared, householdId: hhId),
            if (loadingShared)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (shared.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: Text(
                    'No shared expenses yet.',
                    style: TextStyle(color: AppPalette.textMuted),
                  ),
                ),
              )
            else
              ...shared.map(
                (e) => ExpenseListTile(
                  expense: e,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ExpenseFormScreen(
                        scope: ExpenseScope.shared,
                        householdId: hhId,
                        existing: e,
                      ),
                    ),
                  ),
                  onDelete: () => _confirmDeleteExpense(context, expenses, e),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppPalette.primary),
          const SizedBox(width: 6),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  final HouseholdMember member;
  final String householdId;

  const _MemberTile({required this.member, required this.householdId});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HouseholdProvider>();
    final isAdmin = member.memberRole == 'ADMIN';

    return Card(
      color: AppPalette.surface,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              isAdmin ? AppPalette.accent.withValues(alpha: 0.2) : AppPalette.primary.withValues(alpha: 0.1),
          child: Text(
            member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
            style: TextStyle(color: isAdmin ? AppPalette.accentDark : AppPalette.primary),
          ),
        ),
        title: Text(member.name),
        subtitle: Text('${member.email} · ${isAdmin ? 'Admin' : 'Member'}'),
        trailing: PopupMenuButton<String>(
          onSelected: (action) async {
            switch (action) {
              case 'promote':
                await provider.updateMemberRole(householdId, member.userId, 'ADMIN');
                break;
              case 'demote':
                await provider.updateMemberRole(householdId, member.userId, 'MEMBER');
                break;
              case 'remove':
                await provider.removeMember(householdId, member.userId);
                break;
            }
            final err = provider.memberErrors[householdId];
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(err ?? 'Done.')),
            );
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'promote', child: Text('Make Admin')),
            PopupMenuItem(value: 'demote', child: Text('Make Member')),
            PopupMenuItem(value: 'remove', child: Text('Remove')),
          ],
        ),
      ),
    );
  }
}
