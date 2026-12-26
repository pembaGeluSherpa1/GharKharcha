import 'package:http/http.dart' as http;

import '../models/expense_models.dart';
import 'api_client.dart';

export 'api_client.dart' show ApiException;

class ExpenseApiService {
  final ApiClient api;
  final http.Client httpClient;
  final String? baseUrlOverride;
  final Future<String?> Function()? tokenProvider;

  ExpenseApiService({
    ApiClient? apiClient,
    String? baseUrl,
    http.Client? client,
    this.tokenProvider,
  })  : api = apiClient ?? ApiClient.instance,
        httpClient = client ?? http.Client(),
        baseUrlOverride = baseUrl;

  Future<String?> _token() async =>
      (await tokenProvider?.call()) ?? await api.currentToken();

  Future<http.Response> _send({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool authenticated = true,
  }) async {
    final token = authenticated ? await _token() : null;
    return api.send(
      method: method,
      path: path,
      body: body,
      query: query,
      authenticated: authenticated,
      explicitToken: token,
      baseUrlOverride: baseUrlOverride,
      client: httpClient,
    );
  }

  Future<List<Category>> categories() async {
    final res = await _send(
      method: 'GET',
      path: '/categories',
      authenticated: false,
    );
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(Category.fromJson).toList();
    }
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<List<Expense>> listPersonal(ExpenseFilter filter) async {
    final res = await _send(
      method: 'GET',
      path: '/expenses/personal',
      query: filter.toQuery(scope: ExpenseScope.personal),
    );
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(Expense.fromJson).toList();
    }
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<Expense> createPersonal(ExpenseDraft draft) async {
    final res = await _send(
      method: 'POST',
      path: '/expenses/personal',
      body: _personalBody(draft),
    );
    if (res.statusCode == 201) return Expense.fromJson(ApiClient.decodeMap(res));
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<Expense> updatePersonal(int id, ExpenseDraft draft) async {
    final res = await _send(
      method: 'PATCH',
      path: '/expenses/personal/$id',
      body: _personalBody(draft),
    );
    if (res.statusCode == 200) return Expense.fromJson(ApiClient.decodeMap(res));
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<void> deletePersonal(int id) async {
    final res = await _send(method: 'DELETE', path: '/expenses/personal/$id');
    if (res.statusCode == 204) return;
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<List<Expense>> listShared(String householdId, ExpenseFilter filter) async {
    final res = await _send(
      method: 'GET',
      path: '/households/$householdId/expenses',
      query: filter.toQuery(scope: ExpenseScope.shared),
    );
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(Expense.fromJson).toList();
    }
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<Expense> createShared(String householdId, ExpenseDraft draft) async {
    final res = await _send(
      method: 'POST',
      path: '/households/$householdId/expenses',
      body: _sharedBody(householdId, draft),
    );
    if (res.statusCode == 201) return Expense.fromJson(ApiClient.decodeMap(res));
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<Expense> updateShared(
      String householdId, int id, ExpenseDraft draft) async {
    final res = await _send(
      method: 'PATCH',
      path: '/households/$householdId/expenses/$id',
      body: _sharedBody(householdId, draft),
    );
    if (res.statusCode == 200) return Expense.fromJson(ApiClient.decodeMap(res));
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<void> deleteShared(String householdId, int id) async {
    final res = await _send(
      method: 'DELETE',
      path: '/households/$householdId/expenses/$id',
    );
    if (res.statusCode == 204) return;
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  static Map<String, dynamic> _personalBody(ExpenseDraft draft) => {
        'amount': draft.amount,
        'category_id': draft.categoryId,
        'remark': draft.remark,
        'expense_date': _iso(draft.expenseDate),
        'input_source': draft.inputSource.wire,
      };

  static Map<String, dynamic> _sharedBody(String householdId, ExpenseDraft draft) =>
      {
        'household_id': householdId,
        ..._personalBody(draft),
      };

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _messageFor(int status, String body) {
    switch (status) {
      case 401:
        return 'Session expired. Please sign in again.';
      case 404:
        return 'Not found or you do not have access to it.';
      case 422:
        final validation = ApiClient.validationMessage(status, body);
        return validation.isEmpty
            ? 'Please review the highlighted fields.'
            : validation;
      default:
        return 'Something went wrong (code $status). Please try again.';
    }
  }
}
