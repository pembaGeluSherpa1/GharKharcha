import 'package:flutter/foundation.dart' hide Category;

import '../models/insight_models.dart';
import '../services/insight_api_service.dart';

class InsightProvider extends ChangeNotifier {
  final InsightApiService api;

  InsightProvider({InsightApiService? api, Future<String?> Function()? tokenProvider})
      : api = api ?? InsightApiService(tokenProvider: tokenProvider);

  List<Insight> personalInsights = [];
  ForecastSummary? personalSummary;
  bool loadingPersonal = false;
  bool forecastingPersonal = false;
  String? personalError;

  final Map<String, List<Insight>> sharedInsights = {};
  final Map<String, ForecastSummary?> sharedSummaries = {};
  final Map<String, bool> loadingShared = {};
  final Map<String, bool> forecastingShared = {};
  final Map<String, String?> sharedErrors = {};

  List<Insight> sharedFor(String householdId) =>
      sharedInsights[householdId] ?? const [];

  ForecastSummary? summaryFor(String householdId) => sharedSummaries[householdId];

  void clearError(bool personal, String? householdId) {
    if (personal) {
      personalError = null;
    } else if (householdId != null) {
      sharedErrors[householdId] = null;
    }
    notifyListeners();
  }

  Future<void> loadPersonal() async {
    loadingPersonal = true;
    personalError = null;
    notifyListeners();
    try {
      personalInsights = await api.listPersonal();
    } on InsightApiException catch (e) {
      personalError = e.message;
      personalInsights = [];
    } catch (_) {
      personalError = 'Could not load your insights.';
      personalInsights = [];
    } finally {
      loadingPersonal = false;
      notifyListeners();
    }
  }

  Future<bool> forecastPersonal(ForecastPeriod period) async {
    if (!period.isValid) {
      personalError = 'The period end date must be on or after the start date.';
      notifyListeners();
      return false;
    }
    forecastingPersonal = true;
    personalError = null;
    notifyListeners();
    try {
      personalSummary = await api.forecastPersonal(period);
      personalInsights = personalSummary!.insights;
      return true;
    } on InsightApiException catch (e) {
      personalError = e.message;
      return false;
    } catch (_) {
      personalError = 'Could not generate the forecast.';
      return false;
    } finally {
      forecastingPersonal = false;
      notifyListeners();
    }
  }

  Future<void> loadShared(String householdId) async {
    loadingShared[householdId] = true;
    sharedErrors[householdId] = null;
    notifyListeners();
    try {
      sharedInsights[householdId] = await api.listShared(householdId);
    } on InsightApiException catch (e) {
      sharedErrors[householdId] = e.message;
      sharedInsights[householdId] = [];
    } catch (_) {
      sharedErrors[householdId] = 'Could not load household insights.';
      sharedInsights[householdId] = [];
    } finally {
      loadingShared[householdId] = false;
      notifyListeners();
    }
  }

  Future<bool> forecastShared(String householdId, ForecastPeriod period) async {
    if (!period.isValid) {
      sharedErrors[householdId] =
          'The period end date must be on or after the start date.';
      notifyListeners();
      return false;
    }
    forecastingShared[householdId] = true;
    sharedErrors[householdId] = null;
    notifyListeners();
    try {
      sharedSummaries[householdId] = await api.forecastShared(householdId, period);
      sharedInsights[householdId] = sharedSummaries[householdId]!.insights;
      return true;
    } on InsightApiException catch (e) {
      sharedErrors[householdId] = e.message;
      return false;
    } catch (_) {
      sharedErrors[householdId] = 'Could not generate the forecast.';
      return false;
    } finally {
      forecastingShared[householdId] = false;
      notifyListeners();
    }
  }
}
