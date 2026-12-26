import '../models/expense_model.dart';

class ExpenseService {
  static final ExpenseService _instance = ExpenseService._();
  factory ExpenseService() => _instance;
  ExpenseService._();

  final List<ExpenseModel> _expenses = [];

  List<ExpenseModel> get all => List.unmodifiable(_expenses);

  Future<void> addExpense(ExpenseModel expense) async {
    await Future.delayed(const Duration(milliseconds: 300));
    _expenses.insert(0, expense);
  }
}
