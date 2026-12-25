import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/finance_recovery.dart';
import '../../../localization/app_localizations.dart';
import 'ledger.dart';

/// Transaction safety notice lives in Finance, not the dashboard.
class FinanceRecoveryNotice extends StatelessWidget {
  const FinanceRecoveryNotice(
    this.recovery, {
    required this.api,
    required this.onRefresh,
    super.key,
  });
  final FinanceRecovery recovery;
  final ApiClient api;
  final VoidCallback onRefresh;

  Future<void> _review(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final intent = recovery.pending;
    if (!recovery.ready || intent == null) {
      await recovery.restore();
      return;
    }
    final body = intent.body;
    final kind = switch (intent.path) {
      '/owners/expenses' => l.addExpense,
      '/owners/settlements' => l.ownerRecord,
      '/owners/reversals' => l.ownerReverse,
      _ => l.addIncome,
    };
    final rawAllocations = body['allocations'];
    final allocations = rawAllocations is List
        ? rawAllocations.whereType<Map<String, dynamic>>().toList()
        : null;
    String? amount = body['amount']?.toString();
    if (amount == null && allocations != null) {
      final parts = allocations.map((r) => paise('${r['amount']}')).toList();
      if (parts.every((p) => p != null)) {
        amount = decimal(parts.fold<BigInt>(BigInt.zero, (sum, p) => sum + p!));
      }
    }
    final displayAmount = amount;
    final event =
        body['event_id'] ??
        RegExp(r'^/events/([0-9]+)/income$').firstMatch(intent.path)?.group(1);
    final date = body['expense_date'] ?? body['payment_date'];
    final retry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(kind),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.financeRecoveryHint),
            const SizedBox(height: 12),
            if (event != null) Text('${l.eventWorkspace} #$event'),
            if (body['payer'] case final String payer)
              Text(ownerName(l, payer)),
            if (body['description'] case final String description)
              Text(description),
            if (displayAmount != null) Text(rupees(displayAmount)),
            if (date != null) Text('$date'),
            if (body['payment_method'] case final String method)
              Text(paymentLabels(l)[method] ?? method),
            if (body['payment_reference'] case final String reference)
              if (reference.isNotEmpty) Text(reference),
            if (body['settlement_id'] case final int id)
              Text('${l.ownerRecord} #$id'),
            if (body['reason'] case final String reason) Text(reason),
            if (allocations != null)
              for (final row in allocations)
                Text(
                  '${l.ownerClaim} #${row['claim_id']} · ${rupees(row['amount'].toString())}',
                ),
            const SizedBox(height: 8),
            SelectableText(intent.requestId),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.workRetry),
          ),
        ],
      ),
    );
    if (!context.mounted ||
        retry != true ||
        recovery.busy ||
        !identical(api.financeRecovery, recovery) ||
        recovery.pending?.encoded != intent.encoded) {
      return;
    }
    try {
      await api.post<dynamic>(
        intent.path,
        data: intent.body,
        sessionGuard: () => context.mounted && recovery.active,
      );
      if (context.mounted) {
        onRefresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              recovery.pending == null
                  ? l.financeRecoverySuccess
                  : l.financeRecoveryHint,
            ),
          ),
        );
      }
    } on ApiException {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.financeRecoveryHint)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: recovery,
      builder: (context, _) {
        if (recovery.pending == null && !recovery.failed) {
          return const SizedBox.shrink();
        }
        final colors = Theme.of(context).colorScheme;
        return Material(
          color: colors.errorContainer,
          child: ListTile(
            leading: const Icon(Icons.warning_amber),
            title: Text(
              recovery.ready ? l.financeRecoveryTitle : l.workStorage,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: recovery.busy ? null : () => _review(context),
          ),
        );
      },
    );
  }
}
