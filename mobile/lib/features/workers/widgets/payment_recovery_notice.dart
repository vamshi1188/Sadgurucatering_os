import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/payment_recovery.dart';
import 'workforce_display.dart';

class PaymentRecoveryNotice extends StatelessWidget {
  const PaymentRecoveryNotice(
    this.recovery, {
    required this.onRefresh,
    super.key,
  });
  final PaymentRecovery recovery;
  final VoidCallback onRefresh;

  Future<void> _review(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final intent = recovery.pending;
    if (intent == null || !recovery.ready) {
      await recovery.restore();
      if (context.mounted) onRefresh();
      return;
    }
    final retry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l.workRecovery),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.workRecoveryHint),
            if (intent.serving) Text(l.servingStaff),
            if (intent.payer case final payer?) Text(fundingLabel(l, payer)),
            const SizedBox(height: 12),
            Text(
              l.workIntent(
                intent.assignmentId,
                '₹${intent.amount}',
                businessDate(intent.paymentDate),
              ),
            ),
            Text(methodName(l, intent.paymentMethod)),
            if (intent.paymentReference != null) Text(intent.paymentReference!),
            SelectableText(intent.requestId),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.workCheck),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.workRetry),
          ),
        ],
      ),
    );
    if (retry == null || !context.mounted || recovery.busy) return;
    try {
      if (retry) {
        await recovery.record(intent, retry: true);
      } else {
        await recovery.restore();
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              recovery.pending == null ? l.workSuccess : l.workRecoveryHint,
            ),
          ),
        );
      }
    } on ApiException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              recovery.pending == null ? l.workRejected : l.workRecoveryHint,
            ),
          ),
        );
      }
    } finally {
      if (context.mounted) onRefresh();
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
          child: InkWell(
            onTap: recovery.busy ? null : () => _review(context),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Icon(Icons.warning_amber, color: colors.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      recovery.ready ? l.workRecovery : l.workStorage,
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      recovery.ready ? l.workReview : l.retry,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: colors.onErrorContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: colors.onErrorContainer),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
