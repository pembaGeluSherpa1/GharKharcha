import 'package:flutter/foundation.dart';

import '../models/household_models.dart';
import '../services/household_api_service.dart';

class HouseholdProvider extends ChangeNotifier {
  final HouseholdApiService api;

  HouseholdProvider({HouseholdApiService? api, Future<String?> Function()? tokenProvider})
      : api = api ?? HouseholdApiService(tokenProvider: tokenProvider);

  List<Household> households = [];
  bool loading = false;
  String? error;

  final Map<String, List<HouseholdMember>> membersByHousehold = {};
  final Map<String, bool> loadingMembers = {};
  final Map<String, String?> memberErrors = {};

  void clearError() {
    if (error != null) {
      error = null;
      notifyListeners();
    }
  }

  void clearMemberError(String householdId) {
    if (memberErrors[householdId] != null) {
      memberErrors[householdId] = null;
      notifyListeners();
    }
  }

  Future<void> loadAll() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      households = await api.list();
    } on HouseholdApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not load your households.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<bool> createHousehold(String name) async {
    try {
      final hh = await api.create(name);
      households = [...households, hh];
      notifyListeners();
      return true;
    } on HouseholdApiException catch (e) {
      error = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      error = 'Could not create the household.';
      notifyListeners();
      return false;
    }
  }

  List<HouseholdMember> membersFor(String householdId) =>
      membersByHousehold[householdId] ?? const [];

  Future<void> loadMembers(String householdId) async {
    loadingMembers[householdId] = true;
    memberErrors[householdId] = null;
    notifyListeners();
    try {
      membersByHousehold[householdId] = await api.members(householdId);
    } on HouseholdApiException catch (e) {
      memberErrors[householdId] = e.message;
      membersByHousehold[householdId] = [];
    } catch (_) {
      memberErrors[householdId] = 'Could not load members.';
      membersByHousehold[householdId] = [];
    } finally {
      loadingMembers[householdId] = false;
      notifyListeners();
    }
  }

  Future<bool> addMember(String householdId, String userId, String role) async {
    try {
      await api.addMember(householdId, userId, role);
      await loadMembers(householdId);
      return true;
    } on HouseholdApiException catch (e) {
      memberErrors[householdId] = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      memberErrors[householdId] = 'Could not add the member.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateMemberRole(String householdId, String userId, String role) async {
    try {
      await api.updateMemberRole(householdId, userId, role);
      await loadMembers(householdId);
      return true;
    } on HouseholdApiException catch (e) {
      memberErrors[householdId] = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      memberErrors[householdId] = 'Could not change the role.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeMember(String householdId, String userId) async {
    try {
      await api.removeMember(householdId, userId);
      await loadMembers(householdId);
      return true;
    } on HouseholdApiException catch (e) {
      memberErrors[householdId] = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      memberErrors[householdId] = 'Could not remove the member.';
      notifyListeners();
      return false;
    }
  }
}
