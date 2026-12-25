import 'package:flutter/material.dart';

import '../../../localization/app_localizations.dart';
import '../controllers/event_worker_controller.dart';
import '../models/serving.dart';
import '../models/worker.dart';
import '../screens/worker_payment_screen.dart';
import 'serving_reports.dart';
import 'workforce_display.dart';

class ServingGroupCard extends StatelessWidget {
  const ServingGroupCard({
    super.key,
    required this.controller,
    required this.canEdit,
  });
  final EventWorkerController controller;
  final bool canEdit;

  Future<void> _edit(BuildContext context, ServingGroup? group) async {
    final result = await showDialog<(int, String)>(
      context: context,
      builder: (_) => _GroupForm(group),
    );
    if (result == null || !context.mounted || controller.group != group) return;
    await controller.saveGroup(result.$1, result.$2);
  }

  Future<void> _confirm(BuildContext context, ServingGroup group) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(l.workConfirm),
        content: Text(
          '${group.headcount} × ${inr(group.rate)} = ${inr(group.cost)}\n\n${l.servingLock}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l.workConfirm),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.confirmGroup(group);
    }
  }

  Future<void> _pay(BuildContext context, ServingGroup group) async {
    final payment = await Navigator.push(
      context,
      MaterialPageRoute<WorkerPayment>(
        builder: (_) => WorkerPaymentScreen(
          controller: controller,
          canEdit: true,
          group: group,
        ),
      ),
    );
    if (payment != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.workSuccess)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final group = controller.group;
    final regular = controller.workers.fold<int>(
      0,
      (v, w) => v + wagePaise(w.earnedWage ?? w.agreedWage),
    );
    final combined = fromPaise(regular + wagePaise(group?.cost ?? '0'));
    final due = fromPaise(
      wagePaise(controller.totalPending) + wagePaise(group?.pending ?? '0'),
    );
    final theme = Theme.of(context);
    final enabled = canEdit && !controller.paymentBlocked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!controller.servingFailed) ...[
          DetailLine(l.dashCost, inr(combined)),
          DetailLine(l.servingOutstanding, inr(due)),
          if (controller.summary.hasUnconfirmedWages ||
              group?.confirmed == false)
            Text(l.workCostNote, style: theme.textTheme.bodySmall),
        ],
        Card(
          margin: const EdgeInsets.symmetric(vertical: 14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.servingStaff, style: theme.textTheme.titleLarge),
                if (controller.servingFailed) ...[
                  Text(l.workStale),
                  TextButton(
                    onPressed: controller.isBusy ? null : controller.refresh,
                    child: Text(l.retry),
                  ),
                ] else if (group == null) ...[
                  if (canEdit)
                    FilledButton.tonalIcon(
                      onPressed: enabled ? () => _edit(context, null) : null,
                      icon: const Icon(Icons.group_add_outlined),
                      label: Text(l.servingAdd),
                    )
                  else
                    Text(l.workNoneAssigned),
                ] else ...[
                  Text(
                    '${group.headcount} × ${inr(group.rate)}',
                    style: theme.textTheme.titleMedium,
                  ),
                  DetailLine(
                    group.confirmed ? l.dashConfirmed : l.dashEstimated,
                    inr(group.cost),
                  ),
                  DetailLine(l.workPaidAlready, inr(group.paid)),
                  DetailLine(
                    l.servingOutstanding,
                    group.confirmed ? inr(group.pending!) : '—',
                  ),
                  Text(
                    !group.confirmed
                        ? l.workNotConfirmed
                        : !group.payable
                        ? l.workPaidStatus
                        : group.paid == '0.00'
                        ? l.workUnpaidStatus
                        : l.workPartialStatus,
                    style: theme.textTheme.labelLarge,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (enabled && !group.confirmed) ...[
                        OutlinedButton(
                          onPressed: () => _edit(context, group),
                          child: Text(l.servingEdit),
                        ),
                        FilledButton(
                          onPressed: () => _confirm(context, group),
                          child: Text(l.workConfirm),
                        ),
                      ],
                      if (enabled &&
                          group.payable &&
                          controller.recovery != null)
                        FilledButton(
                          onPressed: () => _pay(context, group),
                          child: Text(l.workRecord),
                        ),
                      if (group.confirmed)
                        TextButton(
                          onPressed: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: Text(l.workPaymentHistory),
                                ),
                                body: SafeArea(
                                  child: ServingReports(
                                    service: controller.service.serving!,
                                    groupId: group.id,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          child: Text(l.workPaymentHistory),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupForm extends StatefulWidget {
  const _GroupForm(this.group);
  final ServingGroup? group;
  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  final key = GlobalKey<FormState>();
  late String count = widget.group?.headcount.toString() ?? '';
  late String rate = widget.group?.rate ?? '';
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final total = servingTotal(count, rate);
    return AlertDialog(
      scrollable: true,
      title: Text(l.servingStaff),
      content: Form(
        key: key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: count,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l.servingCount),
              onChanged: (value) => setState(() => count = value.trim()),
              validator: (_) =>
                  servingTotal(count, '1') == null ? l.servingRange : null,
            ),
            TextFormField(
              initialValue: rate,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l.servingRate,
                prefixText: '₹ ',
              ),
              onChanged: (value) => setState(() => rate = value.trim()),
              validator: (_) => total == null ? l.invalidAmount : null,
            ),
            const SizedBox(height: 12),
            Text(l.dashEstimated),
            Text(
              total == null ? '—' : inr(total),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) {
              Navigator.pop(context, (int.parse(count), rate));
            }
          },
          child: Text(l.save),
        ),
      ],
    );
  }
}
