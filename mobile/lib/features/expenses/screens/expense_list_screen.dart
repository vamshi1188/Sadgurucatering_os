import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/expense_controller.dart';
import '../models/expense.dart';
import '../../finance/owners/ledger.dart';
import '../../finance/owners/payment_fields.dart';
import '../widgets/expense_list.dart';
import '../widgets/expense_summary.dart';

class ExpenseListScreen extends StatefulWidget {
  const ExpenseListScreen({
    required this.controller,
    this.onAddExpense,
    this.canEdit = true,
    super.key,
  });

  final ExpenseController controller;
  final VoidCallback? onAddExpense;
  final bool canEdit;

  @override
  State<ExpenseListScreen> createState() => _ExpenseListScreenState();
}

class _ExpenseListScreenState extends State<ExpenseListScreen> {
  String _filter = 'all';
  Future<void> _classify(Expense expense) async {
    final l = AppLocalizations.of(context)!;
    String? payer;
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          scrollable: true,
          title: Text(l.ownerClassify),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${expense.description} · ${rupees(expense.amount)}'),
              PayerPicker(
                value: payer,
                onChanged: (v) => change(() => payer = v),
              ),
              Text(l.ownerConfirm),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: payer == null
                  ? null
                  : () => Navigator.pop(context, payer),
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) {
      await widget.controller.classify(expense.id, selected);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  Future<void> _confirmDelete(Expense expense) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deleteExpense),
        content: Text(l10n.deleteExpenseConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await widget.controller.deleteExpense(expense.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        if (widget.controller.isLoading && widget.controller.expenses.isEmpty) {
          return LoadingView(message: l10n.loading);
        }

        final error = widget.controller.error;
        if (error != null && widget.controller.expenses.isEmpty) {
          return ErrorView(
            message: localizedAppErrorMessage(l10n, error),
            retryLabel: l10n.retry,
            onRetry: widget.controller.retry,
          );
        }

        final statement = widget.canEdit ? widget.controller.statement : null;
        final claims = <int, OwnerEntry>{
          for (final c in statement?.rows ?? <OwnerEntry>[])
            if (c.expenseId != null) c.expenseId!: c,
        };
        final expenses = widget.controller.expenses.where((e) {
          final claim = claims[e.id];
          return switch (_filter) {
            'me' || 'dad' => claim?.payer == _filter,
            'pending' => claim != null && !claim.paid,
            'paid' => claim != null && claim.paid,
            'unknown' => e.source == null && claim == null,
            _ => true,
          };
        }).toList();
        return RefreshIndicator(
          onRefresh: widget.controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.medium,
              AppSpacing.medium,
              AppSpacing.medium,
              AppSpacing.extraLarge,
            ),
            children: [
              ExpenseSummary(
                label: l10n.totalExpenses,
                amount: widget.controller.totalExpenses,
              ),
              if (error != null) ...[
                const SizedBox(height: AppSpacing.small),
                Text(
                  localizedAppErrorMessage(l10n, error),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: AppSpacing.medium),
              if (widget.onAddExpense != null) ...[
                PrimaryButton(
                  label: l10n.addExpense,
                  icon: Icons.add_rounded,
                  onPressed: widget.controller.isMutating
                      ? null
                      : widget.onAddExpense,
                ),
                const SizedBox(height: AppSpacing.medium),
              ],
              if (statement != null) ...[
                _Contributions(statement),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final e in {
                      'all': l10n.workAll,
                      'me': l10n.personalMe,
                      'dad': l10n.personalDad,
                      'pending': l10n.ownerPending,
                      'paid': l10n.ownerPaid,
                      'unknown': l10n.ownerUnknown,
                    }.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: _filter == e.key,
                        onSelected: (_) => setState(() => _filter = e.key),
                      ),
                  ],
                ),
              ],
              if (expenses.isEmpty)
                EmptyView(message: l10n.noExpenseRecords)
              else
                ExpenseList(
                  expenses: expenses,
                  claims: claims,
                  onClassify: statement != null && !widget.controller.isMutating
                      ? _classify
                      : null,
                  createdAtLabel: l10n.createdAt,
                  deleteLabel: l10n.deleteExpense,
                  onDelete: widget.canEdit ? _confirmDelete : null,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Contributions extends StatelessWidget {
  const _Contributions(this.statement);
  final OwnerStatement statement;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final summary = statement.summary;
    final people = {for (final p in summary['people'] as List) p['payer']: p};
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(label),
          Text(
            rupees(value),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.ownerContributions,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            line(l.ownerManual, summary['total_manual']),
            line(l.ownerUnknown, summary['unclassified']),
            for (final code in ['me', 'dad']) ...[
              const Divider(),
              Text(
                ownerName(l, code),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final e in {
                'manual': l.ownerManual,
                'workforce': l.ownerFunded,
                'received': l.ownerReceived,
                'current': l.ownerBalance,
              }.entries)
                line(e.value, people[code]?[e.key] ?? '0.00'),
            ],
            const Divider(),
            line(l.ownerCurrent, summary['current']),
          ],
        ),
      ),
    );
  }
}
