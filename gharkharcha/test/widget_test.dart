import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:gharkharcha/main.dart';
import 'package:gharkharcha/models/expense_models.dart';
import 'package:gharkharcha/providers/auth_provider.dart';
import 'package:gharkharcha/providers/expense_provider.dart';
import 'package:gharkharcha/services/expense_api_service.dart';

void main() {
  testWidgets('Login screen renders core fields', (WidgetTester tester) async {
    await tester.pumpWidget(const GharKharchaApp());
    await tester.pump();

    expect(find.text('GharKharcha'), findsWidgets);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Create one'), findsOneWidget);
  });

  testWidgets('Login validation blocks empty submit', (WidgetTester tester) async {
    await tester.pumpWidget(const GharKharchaApp());
    await tester.pump();

    await tester.tap(find.text('Sign In'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  testWidgets('Register screen validates required fields', (WidgetTester tester) async {
    await tester.pumpWidget(const GharKharchaApp());
    await tester.pump();

    await tester.tap(find.text('Create one'));
    await tester.pumpAndSettle();

    final submitButton = find.byType(ElevatedButton);
    await tester.ensureVisible(submitButton);
    await tester.pumpAndSettle();
    await tester.tap(submitButton);
    await tester.pump();

    expect(find.text('Name is required'), findsOneWidget);
    expect(find.text('City is required'), findsOneWidget);
    expect(find.text('State is required'), findsOneWidget);
  });

  testWidgets('AuthProvider surfaces readable login error', (WidgetTester tester) async {
    final provider = AuthProvider();
    final ok = await provider.login('nobody@example.com', 'WrongPass1');
    expect(ok, false);
    expect(provider.error, isNotNull);
    expect(provider.error, isNot(contains('Exception')));
  });

  test('Expense parses scope, source and nested category', () {
    final expense = Expense.fromJson({
      'id': 7,
      'amount': 250,
      'remark': 'Aalu kineko',
      'scope': 'SHARED',
      'input_source': 'OCR',
      'expense_date': '2025-06-15',
      'category_id': 3,
      'category': {'id': 3, 'type': 'Transportation'},
      'user_id': 'u-1',
      'household_id': 'hh-1',
    });

    expect(expense.scope, ExpenseScope.shared);
    expect(expense.inputSource, InputSource.ocr);
    expect(expense.categoryType, 'Transportation');
    expect(expense.householdId, 'hh-1');
  });

  test('Personal and shared filters stay isolated in query params', () {
    final filter = ExpenseFilter(
      categoryId: 2,
      fromDate: DateTime(2025, 1, 1),
      toDate: DateTime(2025, 2, 1),
      inputSource: InputSource.voice,
      userId: 'u-9',
    );

    final personal = filter.toQuery(scope: ExpenseScope.personal);
    final shared = filter.toQuery(scope: ExpenseScope.shared);

    expect(personal.containsKey('user_id'), false);
    expect(shared['user_id'], 'u-9');
    expect(personal['category_id'], '2');
    expect(personal['input_source'], 'VOICE');
    expect(personal['from_date'], '2025-01-01');
    expect(personal['to_date'], '2025-02-01');
  });

  ExpenseProvider offlineProvider() => ExpenseProvider(
        api: ExpenseApiService(
          baseUrl: 'http://127.0.0.1:1',
          client: http.Client(),
        ),
      );

  ExpenseDraft draft(int i) => ExpenseDraft(
        amount: 100.0 + i,
        categoryId: 1,
        remark: 'Item $i',
        expenseDate: DateTime(2025, 5, 10),
        inputSource: InputSource.ocr,
        scope: ExpenseScope.personal,
      );

  test('Batch queue keeps failed items and reports per-item failures', () async {
    final provider = offlineProvider();
    provider.addDraft(draft(1));
    provider.addDraft(draft(2));
    provider.addDraft(draft(3));
    expect(provider.draftCount, 3);

    final outcome = await provider.submitBatch();

    expect(outcome.attempted, 3);
    expect(outcome.succeeded, 0);
    expect(outcome.failureMessages.length, 3);
    expect(provider.draftCount, 3);
    for (final d in provider.drafts) {
      expect(d.error, isNotNull);
    }
  });

  test('Draft queue supports edit and remove without losing other items', () {
    final provider = offlineProvider();
    provider.addDraft(draft(1));
    provider.addDraft(draft(2));
    provider.addDraft(draft(3));

    provider.updateDraft(
      1,
      provider.drafts[1].copyWith(amount: 999.0, remark: 'Edited'),
    );
    expect(provider.drafts[1].amount, 999.0);
    expect(provider.drafts[1].remark, 'Edited');
    expect(provider.drafts[0].remark, 'Item 1');
    expect(provider.drafts[2].remark, 'Item 3');

    provider.removeDraftAt(0);
    expect(provider.draftCount, 2);
    expect(provider.drafts[0].remark, 'Edited');
    expect(provider.drafts[1].remark, 'Item 3');

    provider.clearDrafts();
    expect(provider.draftCount, 0);
  });

  test('Network failures set readable errors without throwing', () async {
    final provider = offlineProvider();

    await provider.loadCategories();
    expect(provider.categoriesError, isNotNull);
    expect(provider.categoriesError, isNot(contains('Exception')));

    await provider.loadPersonal();
    expect(provider.personalError, isNotNull);
    expect(provider.personalError, isNot(contains('Exception')));

    await provider.loadShared('hh-404');
    expect(provider.sharedErrors['hh-404'], isNotNull);
    expect(provider.sharedFor('hh-404'), isEmpty);

    final saved = await provider.saveExpense(draft(1));
    expect(saved, false);
    expect(provider.personalError, isNotNull);

    final deleted = await provider.deleteExpense(ExpenseScope.shared, 1, 'hh-x');
    expect(deleted, false);
    expect(provider.sharedErrors['hh-x'], isNotNull);
  });
}
