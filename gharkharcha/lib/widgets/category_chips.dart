import 'package:flutter/material.dart';

const List<Map<String, dynamic>> kCategories = [
  {'label': 'Food',           'icon': Icons.restaurant_outlined},
  {'label': 'Groceries',      'icon': Icons.shopping_basket_outlined},
  {'label': 'Transport',      'icon': Icons.directions_bus_outlined},
  {'label': 'Utilities',      'icon': Icons.bolt_outlined},
  {'label': 'Entertainment',  'icon': Icons.movie_outlined},
  {'label': 'Education',      'icon': Icons.school_outlined},
  {'label': 'Healthcare',     'icon': Icons.local_hospital_outlined},
  {'label': 'Shopping',       'icon': Icons.shopping_bag_outlined},
  {'label': 'Assets',         'icon': Icons.account_balance_outlined},
  {'label': 'Other',          'icon': Icons.more_horiz_rounded},
];

class CategoryChips extends StatelessWidget {
  final String selected;
  final void Function(String) onSelect;

  const CategoryChips({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: kCategories.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final cat    = kCategories[i];
          final label  = cat['label'] as String;
          final icon   = cat['icon'] as IconData;
          final active = label == selected;

          return GestureDetector(
            onTap: () => onSelect(label),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: active ? const Color(0xFF2E7D32) : const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: active
                      ? const Color(0xFF2E7D32)
                      : const Color(0xFFE0E0E0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 14,
                    color: active ? Colors.white : const Color(0xFF616161),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : const Color(0xFF424242),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
