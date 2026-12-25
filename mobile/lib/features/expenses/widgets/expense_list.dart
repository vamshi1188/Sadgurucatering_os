import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../models/expense.dart';
import '../../finance/owners/ledger.dart';
import 'expense_card.dart';

class ExpenseList extends StatelessWidget {
  const ExpenseList({
    required this.expenses,
    required this.createdAtLabel,
    required this.deleteLabel,
    this.onDelete,
    this.onClassify,
    this.claims = const {},
    super.key,
  });

  final List<Expense> expenses;
  final Map<int, OwnerEntry> claims;
  final ValueChanged<Expense>? onClassify;
  final String createdAtLabel;
  final String deleteLabel;
  final ValueChanged<Expense>? onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final expense in expenses) ...[
          ExpenseCard(
            expense: expense,
            claim: claims[expense.id],
            onClassify: onClassify == null ? null : () => onClassify!(expense),
            createdAtLabel: createdAtLabel,
            deleteLabel: deleteLabel,
            onDelete: onDelete == null ? null : () => onDelete!(expense),
          ),
          const SizedBox(height: AppSpacing.small),
        ],
      ],
    );
  }
}
