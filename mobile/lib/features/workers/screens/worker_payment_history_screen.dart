
import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/event_worker_controller.dart';
import '../models/worker.dart';

class WorkerPaymentHistoryScreen extends StatefulWidget {
  const WorkerPaymentHistoryScreen({
    required this.controller,
    required this.assignment,
    super.key,
  });

  final EventWorkerController controller;
  final EventWorker assignment;

  @override
  State<WorkerPaymentHistoryScreen> createState() =>
      _WorkerPaymentHistoryScreenState();
}

class _WorkerPaymentHistoryScreenState
    extends State<WorkerPaymentHistoryScreen> {
  List<WorkerPayment>? _payments;

  bool _isLoading = false;
  bool _hasFailed = false;

  AppError? _error;

  EventWorkerController get controller =>
      widget.controller;

  EventWorker get assignment =>
      controller.findAssignment(widget.assignment.id) ??
      widget.assignment;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _load();
      }
    });
  }

  Future<void> _load() async {
    if (_isLoading || !mounted) {
      return;
    }

    setState(() {
      _isLoading = true;
      _hasFailed = false;
      _error = null;
    });

    final payments = await controller.loadPayments(
      widget.assignment.id,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isLoading = false;

      if (payments == null) {
        _hasFailed = true;
        _error = controller.error;
        _payments = null;
      } else {
        _payments = List.unmodifiable(payments);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment history'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _buildBody(context, l10n),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    if (_isLoading && _payments == null) {
      return LoadingView(message: l10n.loading);
    }

    if (_hasFailed) {
      final error = _error;

      return ErrorView(
        message: error == null
            ? 'Unable to load payment history'
            : localizedAppErrorMessage(l10n, error),
        retryLabel: l10n.retry,
        onRetry: _load,
      );
    }

    final payments = _payments;

    if (payments == null) {
      return LoadingView(message: l10n.loading);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(
          AppSpacing.medium,
        ),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(
                AppSpacing.medium,
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      const SizedBox(
                        width: AppSpacing.medium,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              assignment.workerName,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge,
                            ),
                            Text(assignment.workRole),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  Text(
                    'Total payments: ${payments.length}',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium,
                  ),
                ],
              ),
            ),
          ),

          if (_isLoading)
            const LinearProgressIndicator(),

          const SizedBox(height: AppSpacing.large),

          Text(
            'Payment transactions',
            style: Theme.of(context)
                .textTheme
                .titleMedium,
          ),

          const SizedBox(height: AppSpacing.medium),

          if (payments.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(
                vertical: AppSpacing.extraLarge,
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 56,
                  ),
                  SizedBox(height: AppSpacing.medium),
                  Text('No payments recorded'),
                ],
              ),
            ),

          for (final payment in payments)
            _PaymentHistoryCard(payment: payment),
        ],
      ),
    );
  }
}

class _PaymentHistoryCard extends StatelessWidget {
  const _PaymentHistoryCard({
    required this.payment,
  });

  final WorkerPayment payment;

  String get _methodLabel {
    switch (payment.paymentMethod) {
      case WorkerPaymentMethod.cash:
        return 'Cash';
      case WorkerPaymentMethod.upi:
        return 'UPI';
      case WorkerPaymentMethod.bankTransfer:
        return 'Bank transfer';
      case WorkerPaymentMethod.other:
        return 'Other';
    }
  }

  IconData get _methodIcon {
    switch (payment.paymentMethod) {
      case WorkerPaymentMethod.cash:
        return Icons.payments_outlined;
      case WorkerPaymentMethod.upi:
        return Icons.qr_code;
      case WorkerPaymentMethod.bankTransfer:
        return Icons.account_balance_outlined;
      case WorkerPaymentMethod.other:
        return Icons.account_balance_wallet_outlined;
    }
  }

  String _recordedAtInIndia(DateTime date) {
    final indiaTime = date.toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );

    final day = indiaTime.day.toString().padLeft(2, '0');
    final month =
        indiaTime.month.toString().padLeft(2, '0');
    final year = indiaTime.year;

    final hour =
        indiaTime.hour.toString().padLeft(2, '0');
    final minute =
        indiaTime.minute.toString().padLeft(2, '0');

    return '$day-$month-$year $hour:$minute IST';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(
        bottom: AppSpacing.medium,
      ),
      child: Padding(
        padding: const EdgeInsets.all(
          AppSpacing.medium,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      theme.colorScheme.primaryContainer,
                  child: Icon(
                    _methodIcon,
                    color:
                        theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(
                  width: AppSpacing.medium,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        '₹${payment.amount}',
                        style: theme.textTheme.titleLarge
                            ?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(_methodLabel),
                    ],
                  ),
                ),
                Icon(
                  Icons.check_circle_outline,
                  color: theme.colorScheme.primary,
                ),
              ],
            ),

            const Divider(),

            _detailRow(
              context,
              'Payment date',
              payment.paymentDate,
            ),

            _detailRow(
              context,
              'Transaction ID',
              '#${payment.id}',
            ),

            if (payment.paymentReference != null &&
                payment.paymentReference!.isNotEmpty)
              _detailRow(
                context,
                'Reference',
                payment.paymentReference!,
              ),

            _detailRow(
              context,
              'Recorded at',
              _recordedAtInIndia(payment.createdAt),
            ),

            const SizedBox(height: AppSpacing.small),

            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(
                bottom: AppSpacing.small,
              ),
              title: const Text('Transaction details'),
              children: [
                _detailRow(
                  context,
                  'Recorded by user',
                  payment.recordedBy?.toString() ?? '—',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Request ID',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    payment.requestId,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(
    BuildContext context,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 5,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall,
            ),
          ),
          const SizedBox(width: AppSpacing.small),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
