import 'package:flutter/material.dart';

import '../../../core/design/app_radii.dart';
import '../../../core/design/app_spacing.dart';
import '../models/expense.dart';
import '../../finance/owners/ledger.dart';
import '../../../localization/app_localizations.dart';

class ExpenseCard extends StatelessWidget {
  const ExpenseCard({
    required this.expense,
    this.claim,
    this.onClassify,
    required this.createdAtLabel,
    required this.deleteLabel,
    required this.onDelete,
    super.key,
  });

  final Expense expense;
  final OwnerEntry? claim;
  final VoidCallback? onClassify;
  final String createdAtLabel;
  final String deleteLabel;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              expense.description,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (expense.source case final source?)
              Text(switch (source) {
                'serving_estimate' => l.servingEstimate,
                'serving_wage' => l.servingWage,
                'worker_estimate' => l.workEstimate,
                _ => l.workWage,
              })
            else ...[
              Text('$createdAtLabel · ${expense.createdAt.toLocal()}'),
              if (claim case final entry?) ...[
                Text(
                  '${l.paymentPayer} · ${ownerName(l, entry.payer)} · ${entry.date}',
                ),
                Text(
                  entry.paid
                      ? l.ownerPaid
                      : '${l.ownerBalance} · ${rupees(entry.remaining)}',
                ),
              ] else if (onClassify != null)
                TextButton.icon(
                  onPressed: onClassify,
                  icon: const Icon(Icons.person_add_alt),
                  label: Text(l.ownerClassify),
                ),
            ],
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  expense.amount,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (onDelete != null &&
                    claim == null &&
                    expense.source == null &&
                    expense.id > 0)
                  IconButton(
                    onPressed: onDelete,
                    tooltip: deleteLabel,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
