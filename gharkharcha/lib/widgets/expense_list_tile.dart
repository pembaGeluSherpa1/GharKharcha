import 'package:flutter/material.dart';
import '../models/expense_model.dart';
import '../widgets/category_chips.dart';

class ExpenseListTile extends StatelessWidget {
  final ExpenseModel expense;

  const ExpenseListTile({super.key, required this.expense});

  IconData _iconFor(String category) {
    final match = kCategories.firstWhere(
      (c) => c['label'] == category,
      orElse: () => kCategories.last,
    );
    return match['icon'] as IconData;
  }

  IconData _sourceIcon(InputSource src) {
    switch (src) {
      case InputSource.voice: return Icons.mic_rounded;
      case InputSource.ocr:   return Icons.document_scanner_outlined;
      case InputSource.manual: return Icons.edit_outlined;
    }
  }

  String _formatDate(DateTime d) {
    final months = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _iconFor(expense.category),
              color: const Color(0xFF2E7D32),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.remark.isEmpty ? expense.category : expense.remark,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1B1B1B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      expense.category,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF9E9E9E),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      _sourceIcon(expense.inputSource),
                      size: 11,
                      color: const Color(0xFFBDBDBD),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      _formatDate(expense.expenseDate),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFBDBDBD),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Text(
            'Rs. ${expense.amount.toStringAsFixed(0)}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF2E7D32),
            ),
          ),
        ],
      ),
    );
  }
}
