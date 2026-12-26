enum ExpenseScope { personal, shared }

enum InputSource { manual, voice, ocr }

class ExpenseModel {
  final String id;
  final double amount;
  final String remark;
  final String category;
  final DateTime expenseDate;
  final ExpenseScope scope;
  final InputSource inputSource;

  const ExpenseModel({
    required this.id,
    required this.amount,
    required this.remark,
    required this.category,
    required this.expenseDate,
    required this.scope,
    required this.inputSource,
  });
}
