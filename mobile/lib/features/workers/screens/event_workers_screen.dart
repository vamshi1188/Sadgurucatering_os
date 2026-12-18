import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/event_worker_controller.dart';
import '../models/worker.dart';

class EventWorkersScreen extends StatefulWidget {
  const EventWorkersScreen({
    required this.controller,
    required this.canEdit,
    this.onAssignWorker,
    this.onEditAssignment,
    this.onRecordPayment,
    this.onViewPayments,
    super.key,
  });

  final EventWorkerController controller;
  final bool canEdit;

  final VoidCallback? onAssignWorker;
  final ValueChanged<EventWorker>? onEditAssignment;
  final ValueChanged<EventWorker>? onRecordPayment;
  final ValueChanged<EventWorker>? onViewPayments;

  @override
  State<EventWorkersScreen> createState() => _EventWorkersScreenState();
}

class _EventWorkersScreenState extends State<EventWorkersScreen> {
  String _search = '';

  WorkerPaymentStatus? _statusFilter;

  EventWorkerController get controller => widget.controller;

  @override
  void initState() {
    super.initState();

    controller.load();
  }

  List<EventWorker> get _filteredWorkers {
    final search = _search.trim().toLowerCase();

    return controller.workers
        .where((worker) {
          final matchesSearch =
              worker.workerName.toLowerCase().contains(search) ||
              worker.workRole.toLowerCase().contains(search);

          final matchesStatus =
              _statusFilter == null || worker.paymentStatus == _statusFilter;

          return matchesSearch && matchesStatus;
        })
        .toList(growable: false);
  }

  bool get _canMutate =>
      widget.canEdit &&
      controller.hasLoaded &&
      !controller.isBusy &&
      !controller.isStale &&
      !controller.hasPendingPayment;

  Future<void> _retryPayment() async {
    if (!widget.canEdit || controller.isBusy) {
      return;
    }

    final payment = await controller.retryPendingPayment();

    if (!mounted || payment == null) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Payment recorded successfully')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final error = controller.error;

        if (!controller.hasLoaded && controller.isLoading) {
          return LoadingView(message: l10n.loading);
        }

        if (!controller.hasLoaded && error != null) {
          return ErrorView(
            message: localizedAppErrorMessage(l10n, error),
            retryLabel: l10n.retry,
            onRetry: controller.isBusy ? null : controller.retry,
          );
        }

        if (!controller.hasLoaded) {
          return LoadingView(message: l10n.loading);
        }

        final workers = _filteredWorkers;

        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.medium),
            children: [
              _WageSummary(summary: controller.summary),

              if (controller.isBusy) ...[
                const SizedBox(height: AppSpacing.small),
                const LinearProgressIndicator(),
              ],

              if (error != null) ...[
                const SizedBox(height: AppSpacing.medium),
                Text(
                  localizedAppErrorMessage(l10n, error),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],

              if (controller.isStale) ...[
                const SizedBox(height: AppSpacing.medium),
                _buildStaleNotice(context),
              ],

              if (controller.hasPendingPayment) ...[
                const SizedBox(height: AppSpacing.medium),
                _buildPendingPaymentNotice(context),
              ],

              const SizedBox(height: AppSpacing.medium),

              if (widget.canEdit && widget.onAssignWorker != null)
                FilledButton.icon(
                  onPressed: _canMutate ? widget.onAssignWorker : null,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Assign worker'),
                ),

              const SizedBox(height: AppSpacing.medium),

              TextField(
                onChanged: (value) {
                  setState(() {
                    _search = value;
                  });
                },
                decoration: const InputDecoration(
                  labelText: 'Search assigned workers',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: AppSpacing.small),

              _buildStatusFilters(),

              const SizedBox(height: AppSpacing.medium),

              Text(
                '${workers.length} of '
                '${controller.totalWorkers} workers',
                style: Theme.of(context).textTheme.titleMedium,
              ),

              const SizedBox(height: AppSpacing.small),

              if (workers.isEmpty) _buildEmptyState(),

              for (final worker in workers)
                _EventWorkerCard(
                  worker: worker,
                  onEdit: _canMutate && widget.onEditAssignment != null
                      ? () => widget.onEditAssignment!(worker)
                      : null,
                  onRecordPayment:
                      _canMutate &&
                          worker.canRecordPayment &&
                          widget.onRecordPayment != null
                      ? () => widget.onRecordPayment!(worker)
                      : null,
                  onViewPayments:
                      !controller.isBusy && widget.onViewPayments != null
                      ? () => widget.onViewPayments!(worker)
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatusFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _filterChip('All', null),
          const SizedBox(width: AppSpacing.small),
          _filterChip('Not confirmed', WorkerPaymentStatus.notConfirmed),
          const SizedBox(width: AppSpacing.small),
          _filterChip('Unpaid', WorkerPaymentStatus.unpaid),
          const SizedBox(width: AppSpacing.small),
          _filterChip('Partial', WorkerPaymentStatus.partial),
          const SizedBox(width: AppSpacing.small),
          _filterChip('Paid', WorkerPaymentStatus.paid),
        ],
      ),
    );
  }

  Widget _filterChip(String label, WorkerPaymentStatus? status) {
    return ChoiceChip(
      label: Text(label),
      selected: _statusFilter == status,
      onSelected: (_) {
        setState(() {
          _statusFilter = status;
        });
      },
    );
  }

  Widget _buildStaleNotice(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Wage information may be outdated. '
              'Refresh before making further changes.',
            ),
            TextButton.icon(
              onPressed: controller.isBusy ? null : controller.refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingPaymentNotice(BuildContext context) {
    final payment = controller.pendingPayment!;

    final worker = controller.findAssignment(payment.assignmentId);

    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_amber_rounded),
                SizedBox(width: AppSpacing.small),
                Expanded(
                  child: Text(
                    'Unresolved payment',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.small),

            Text(
              '${worker?.workerName ?? 'Worker'}: '
              '₹${payment.amount}',
            ),

            const SizedBox(height: AppSpacing.small),

            const Text(
              'The previous payment outcome is unknown. '
              'Retry the same request before recording '
              'another payment. Do not pay the worker again.',
            ),

            if (widget.canEdit)
              TextButton.icon(
                onPressed: controller.isBusy ? null : _retryPayment,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry original payment record'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.extraLarge),
      child: Column(
        children: [
          const Icon(Icons.groups_outlined, size: 56),

          const SizedBox(height: AppSpacing.medium),

          Text(
            controller.workers.isEmpty
                ? 'No workers assigned to this event'
                : 'No matching workers found',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Displays authoritative event wage totals.
class _WageSummary extends StatelessWidget {
  const _WageSummary({required this.summary});

  final EventWorkerSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Worker wages', style: theme.textTheme.titleLarge),

        const SizedBox(height: AppSpacing.medium),

        Row(
          children: [
            Expanded(
              child: _SummaryTile(
                label: 'Total workers',
                value: '${summary.totalWorkers}',
                icon: Icons.groups_outlined,
              ),
            ),
            const SizedBox(width: AppSpacing.small),
            Expanded(
              child: _SummaryTile(
                label: 'Agreed wages',
                value: '₹${summary.totalAgreedWages}',
                icon: Icons.handshake_outlined,
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.small),

        Row(
          children: [
            Expanded(
              child: _SummaryTile(
                label: 'Earned wages',
                value: '₹${summary.totalEarnedWages}',
                icon: Icons.currency_rupee,
              ),
            ),
            const SizedBox(width: AppSpacing.small),
            Expanded(
              child: _SummaryTile(
                label: 'Paid wages',
                value: '₹${summary.totalPaid}',
                icon: Icons.check_circle_outline,
                color: Colors.green.shade700,
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.small),

        SizedBox(
          width: double.infinity,
          child: _SummaryTile(
            label: 'Pending wages',
            value: '₹${summary.totalPending}',
            icon: Icons.account_balance_wallet_outlined,
            color: theme.colorScheme.error,
          ),
        ),

        if (summary.hasUnconfirmedWages)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.medium),
            child: Text(
              '${summary.unconfirmedWorkers} workers '
              'have unconfirmed wages. Their wages '
              'are not included in the earned or pending totals.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color ?? theme.colorScheme.primary),

            const SizedBox(height: AppSpacing.small),

            Text(label, style: theme.textTheme.bodySmall),

            const SizedBox(height: 4),

            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Displays an individual event worker and wage balance.
class _EventWorkerCard extends StatelessWidget {
  const _EventWorkerCard({
    required this.worker,
    this.onEdit,
    this.onRecordPayment,
    this.onViewPayments,
  });

  final EventWorker worker;

  final VoidCallback? onEdit;
  final VoidCallback? onRecordPayment;
  final VoidCallback? onViewPayments;

  String get _statusLabel {
    switch (worker.paymentStatus) {
      case WorkerPaymentStatus.notConfirmed:
        return 'Not confirmed';

      case WorkerPaymentStatus.unpaid:
        return 'Unpaid';

      case WorkerPaymentStatus.partial:
        return 'Partial';

      case WorkerPaymentStatus.paid:
        return 'Paid';
    }
  }

  Color _statusColor(BuildContext context) {
    switch (worker.paymentStatus) {
      case WorkerPaymentStatus.notConfirmed:
        return Theme.of(context).colorScheme.onSurfaceVariant;

      case WorkerPaymentStatus.unpaid:
        return Theme.of(context).colorScheme.error;

      case WorkerPaymentStatus.partial:
        return Colors.orange.shade800;

      case WorkerPaymentStatus.paid:
        return Colors.green.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = _statusColor(context);

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.medium),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.person_outline)),

                const SizedBox(width: AppSpacing.small),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        worker.workerName,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(worker.workRole),
                    ],
                  ),
                ),

                if (onEdit != null)
                  IconButton(
                    tooltip: 'Edit assignment',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                  ),
              ],
            ),

            const SizedBox(height: AppSpacing.small),

            Text(
              _statusLabel,
              style: TextStyle(fontWeight: FontWeight.w600, color: statusColor),
            ),

            const Divider(),

            _amountRow(context, 'Agreed wage', worker.agreedWage),

            _amountRow(context, 'Earned wage', worker.earnedWage),

            _amountRow(context, 'Paid', worker.paidAmount),

            _amountRow(
              context,
              'Pending',
              worker.pendingAmount,
              color: worker.hasPendingWages ? theme.colorScheme.error : null,
            ),

            if (worker.notes != null && worker.notes!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.small),
              Text(worker.notes!, style: theme.textTheme.bodySmall),
            ],

            const SizedBox(height: AppSpacing.small),

            Wrap(
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              children: [
                if (!worker.isWageConfirmed && onEdit != null)
                  FilledButton.tonalIcon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Confirm wages'),
                  ),

                if (onRecordPayment != null)
                  FilledButton.icon(
                    onPressed: onRecordPayment,
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Record payment'),
                  ),

                if (onViewPayments != null)
                  OutlinedButton.icon(
                    onPressed: onViewPayments,
                    icon: const Icon(Icons.history),
                    label: const Text('Payment history'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountRow(
    BuildContext context,
    String label,
    String? amount, {
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),

          const SizedBox(width: AppSpacing.small),

          Flexible(
            child: Text(
              amount == null ? '—' : '₹$amount',
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
