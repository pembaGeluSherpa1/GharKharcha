import 'package:flutter/foundation.dart' hide Category;

import '../models/expense_models.dart';
import '../services/expense_api_service.dart';

class ExpenseProvider extends ChangeNotifier {
  final ExpenseApiService api;

  ExpenseProvider({ExpenseApiService? api, Future<String?> Function()? tokenProvider})
      : api = api ?? ExpenseApiService(tokenProvider: tokenProvider);

  Future<void> initialLoad() async {
    await loadCategories();
    await loadPersonal();
  }

  final List<Category> _categories = [];
  bool loadingCategories = false;
  String? categoriesError;

  List<Expense> personalExpenses = [];
  ExpenseFilter personalFilter = const ExpenseFilter();
  bool loadingPersonal = false;
  String? personalError;

  final Map<String, List<Expense>> sharedExpenses = {};
  final Map<String, ExpenseFilter> sharedFilters = {};
  final Map<String, bool> loadingShared = {};
  final Map<String, String?> sharedErrors = {};

  final List<ExpenseDraft> _drafts = [];
  bool submittingBatch = false;

  List<Category> get categories => _categories.toList(growable: false);
  List<ExpenseDraft> get drafts => _drafts.toList(growable: false);
  int get draftCount => _drafts.length;

  ExpenseFilter filterFor(String householdId) =>
      sharedFilters[householdId] ?? const ExpenseFilter();

  List<Expense> sharedFor(String householdId) =>
      sharedExpenses[householdId] ?? const [];

  void clearError(ExpenseScope scope, String? householdId) {
    if (scope == ExpenseScope.personal) {
      personalError = null;
    } else if (householdId != null) {
      sharedErrors[householdId] = null;
    }
    notifyListeners();
  }

  Future<void> loadCategories() async {
    loadingCategories = true;
    categoriesError = null;
    notifyListeners();
    try {
      final list = await api.categories();
      _categories
        ..clear()
        ..addAll(list);
    } on ApiException catch (e) {
      categoriesError = e.message;
    } catch (_) {
      categoriesError = 'Could not load categories.';
    } finally {
      loadingCategories = false;
      notifyListeners();
    }
  }

  Category? categoryById(int id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> loadPersonal() async {
    loadingPersonal = true;
    personalError = null;
    notifyListeners();
    try {
      personalExpenses = await api.listPersonal(personalFilter);
    } on ApiException catch (e) {
      personalError = e.message;
    } catch (_) {
      personalError = 'Could not load your expenses.';
    } finally {
      loadingPersonal = false;
      notifyListeners();
    }
  }

  Future<void> updatePersonalFilter(ExpenseFilter filter) async {
    personalFilter = filter;
    await loadPersonal();
  }

  Future<void> loadShared(String householdId) async {
    loadingShared[householdId] = true;
    sharedErrors[householdId] = null;
    notifyListeners();
    try {
      sharedExpenses[householdId] =
          await api.listShared(householdId, filterFor(householdId));
    } on ApiException catch (e) {
      sharedErrors[householdId] = e.message;
      sharedExpenses[householdId] = [];
    } catch (_) {
      sharedErrors[householdId] = 'Could not load shared expenses.';
      sharedExpenses[householdId] = [];
    } finally {
      loadingShared[householdId] = false;
      notifyListeners();
    }
  }

  Future<void> updateSharedFilter(String householdId, ExpenseFilter filter) async {
    sharedFilters[householdId] = filter;
    await loadShared(householdId);
  }

  Future<bool> saveExpense(ExpenseDraft draft, {int? existingId}) async {
    try {
      if (draft.scope == ExpenseScope.personal) {
        if (existingId == null) {
          await api.createPersonal(draft);
        } else {
          await api.updatePersonal(existingId, draft);
        }
        await loadPersonal();
      } else {
        final hh = draft.householdId;
        if (hh == null) return false;
        if (existingId == null) {
          await api.createShared(hh, draft);
        } else {
          await api.updateShared(hh, existingId, draft);
        }
        await loadShared(hh);
      }
      return true;
    } on ApiException catch (e) {
      _setErrorFor(draft.scope, draft.householdId, e.message);
      return false;
    } catch (_) {
      _setErrorFor(draft.scope, draft.householdId, 'Could not save the expense.');
      return false;
    }
  }

  Future<bool> deleteExpense(ExpenseScope scope, int id, String? householdId) async {
    try {
      if (scope == ExpenseScope.personal) {
        await api.deletePersonal(id);
        await loadPersonal();
      } else {
        if (householdId == null) return false;
        await api.deleteShared(householdId, id);
        await loadShared(householdId);
      }
      return true;
    } on ApiException catch (e) {
      _setErrorFor(scope, householdId, e.message);
      return false;
    } catch (_) {
      _setErrorFor(scope, householdId, 'Could not delete the expense.');
      return false;
    }
  }

  void addDraft(ExpenseDraft draft) {
    _drafts.add(draft);
    notifyListeners();
  }

  void updateDraft(int index, ExpenseDraft draft) {
    if (index < 0 || index >= _drafts.length) return;
    _drafts[index] = draft;
    notifyListeners();
  }

  void removeDraftAt(int index) {
    if (index < 0 || index >= _drafts.length) return;
    _drafts.removeAt(index);
    notifyListeners();
  }

  void clearDrafts() {
    _drafts.clear();
    notifyListeners();
  }

  Future<BatchOutcome> submitBatch() async {
    final attempted = _drafts.length;
    if (attempted == 0) {
      return const BatchOutcome(attempted: 0, succeeded: 0, failureMessages: []);
    }

    submittingBatch = true;
    final failures = <String>[];
    final kept = <ExpenseDraft>[];
    var succeeded = 0;
    notifyListeners();

    for (var i = 0; i < _drafts.length; i++) {
      final draft = _drafts[i].copyWith(clearError: true);
      try {
        if (draft.scope == ExpenseScope.personal) {
          await api.createPersonal(draft);
        } else if (draft.householdId != null) {
          await api.createShared(draft.householdId!, draft);
        } else {
          throw ApiException('Missing household for shared item.', 0);
        }
        succeeded++;
      } on ApiException catch (e) {
        failures.add('Item ${i + 1}: ${e.message}');
        kept.add(draft.copyWith(error: e.message));
      } catch (_) {
        failures.add('Item ${i + 1}: Could not save this item.');
        kept.add(draft.copyWith(error: 'Could not save this item.'));
      }
    }

    _drafts
      ..clear()
      ..addAll(kept);

    if (succeeded > 0) {
      await loadPersonal();
      for (final id in sharedFilters.keys) {
        await loadShared(id);
      }
    }

    submittingBatch = false;
    notifyListeners();
    return BatchOutcome(
      attempted: attempted,
      succeeded: succeeded,
      failureMessages: failures,
    );
  }

  void _setErrorFor(ExpenseScope scope, String? householdId, String message) {
    if (scope == ExpenseScope.personal) {
      personalError = message;
    } else if (householdId != null) {
      sharedErrors[householdId] = message;
    }
    notifyListeners();
  }
}
