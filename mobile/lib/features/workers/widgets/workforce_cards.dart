import 'package:flutter/material.dart';

import '../../../core/widgets/app_card.dart';
import '../../../localization/app_localizations.dart';
import '../models/worker.dart';
import '../models/workforce_report.dart';
import 'workforce_display.dart';

Map<String, String> metricNames(AppLocalizations l) => {
  'earned': l.workEarned,
  'worked': l.workedEvents,
  'cash': l.workCash,
  'allocated': l.workPaid,
  'outstanding': l.workOutstanding,
  'average': l.workAverage,
};

class WorkerIdentity extends StatelessWidget {
  const WorkerIdentity(
    this.worker, {
    this.rank,
    this.registration = false,
    super.key,
  });
  final Worker worker;
  final int? rank;
  final bool registration;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          child: Icon(
            worker.active ? Icons.person_outline : Icons.person_off_outlined,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rank == null ? worker.name : l.workRank(rank!, worker.name),
                style: theme.textTheme.titleMedium,
              ),
              Text(
                [
                  l.workID(worker.id),
                  if (worker.defaultRole != null) worker.defaultRole!,
                  worker.active ? l.active : l.inactive,
                ].join(' · '),
              ),
              if (worker.phone != null) Text(worker.phone!),
              if (registration && worker.address != null) Text(worker.address!),
              if (registration)
                Text(
                  l.workRegisteredOn(
                    businessTime(worker.createdAt).split(' ').first,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class WorkerMetricsCard extends StatelessWidget {
  const WorkerMetricsCard(
    this.row, {
    required this.open,
    required this.section,
    required this.sort,
    this.unpaid,
    super.key,
  });
  final WorkerRow row;
  final WorkSection section;
  final String sort;
  final VoidCallback open;
  final VoidCallback? unpaid;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final m = row.metrics;
    final values = {
      'worked': '${m.worked}',
      'earned': inr(m.earned),
      'allocated': inr(m.allocated),
      'outstanding': inr(m.outstanding),
      'cash': inr(m.cash),
      'average': inr(m.average),
    };
    final labels = metricNames(l);
    final rank = section == WorkSection.rankings;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: open,
            child: WorkerIdentity(row.worker, rank: row.rank),
          ),
          const Divider(),
          if (rank)
            DefaultTextStyle.merge(
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
              child: DetailLine(labels[sort]!, values[sort]!),
            ),
          for (final key in ['worked', 'earned', 'allocated', 'outstanding'])
            if (!rank || key != sort)
              DetailLine(
                key == 'outstanding' ? l.workOwed : labels[key]!,
                values[key]!,
              ),
          if (section == WorkSection.outstanding) ...[
            DetailLine(l.workLifetime, inr(m.allOutstanding)),
            DetailLine(l.workUnpaid, '${m.unpaid}'),
            DetailLine(l.workPartial, '${m.partial}'),
            if (m.oldest != null)
              DetailLine(l.workOldest, businessDate(m.oldest!)),
          ],
          if (m.unconfirmed > 0) DetailLine(l.workOpen, '${m.unconfirmed}'),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(onPressed: open, child: Text(l.workProfileLink)),
              if (unpaid != null)
                FilledButton.tonal(
                  onPressed: unpaid,
                  child: Text(l.workDueLink),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class AssignmentCard extends StatelessWidget {
  const AssignmentCard(
    this.item, {
    required this.open,
    required this.recent,
    this.record,
    super.key,
  });
  final WorkEvent item;
  final VoidCallback open;
  final bool recent;
  final VoidCallback? record;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final a = item.assignment;
    final state = switch (item.status) {
      'upcoming' => l.upcoming,
      'running' => l.running,
      _ => l.completed,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${item.title} · #${a.eventId}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text('${businessDate(item.date)} · $state'),
          Text(item.venue),
          if (recent) Text(l.workUpdated(businessTime(item.activity))),
          const Divider(),
          Text(
            '${a.workerName} · ${a.workRole}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          DetailLine(l.workAgreed, inr(a.agreedWage)),
          DetailLine(
            l.workEarned,
            a.earnedWage == null ? l.workNotConfirmed : inr(a.earnedWage!),
          ),
          DetailLine(l.workPaid, inr(a.paidAmount)),
          DetailLine(
            l.workBalance,
            a.pendingAmount == null ? '—' : inr(a.pendingAmount!),
          ),
          DetailLine(l.status, statusName(l, a.paymentStatus)),
          if (a.notes != null) Text(a.notes!),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(onPressed: open, child: Text(l.eventWorkspace)),
              if (record != null)
                FilledButton.tonal(
                  onPressed: record,
                  child: Text(l.workRecord),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class PaymentCard extends StatelessWidget {
  const PaymentCard(this.item, {super.key});
  final WorkPayment item;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final p = item.payment;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(inr(p.amount), style: Theme.of(context).textTheme.titleLarge),
          Text('${item.title} · #${item.eventId}'),
          DetailLine(l.workDate, businessDate(p.paymentDate)),
          DetailLine(l.workMethod, methodName(l, p.paymentMethod)),
          DetailLine(l.workReference, p.paymentReference ?? '—'),
          DetailLine(l.workTransaction, '#${p.id}'),
          DetailLine(l.workRecorded, businessTime(p.createdAt)),
          DetailLine(l.workRecorder, p.recordedBy?.toString() ?? '—'),
          Text(l.workRequest),
          SelectableText(p.requestId),
        ],
      ),
    );
  }
}

class WorkerEarningsRow extends StatelessWidget {
  const WorkerEarningsRow(
    this.row, {
    required this.peak,
    required this.open,
    super.key,
  });
  final WorkerRow row;
  final double peak;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final worker = row.worker;
    final m = row.metrics;
    final latest = row.latestTitle;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      worker.name,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      inr(m.earned),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
              Text(
                [
                  if (worker.defaultRole != null) worker.defaultRole!,
                  l.workID(worker.id),
                  if (!worker.active) l.inactive,
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              WageBar(m.earned, peak),
              if (m.unconfirmed > 0)
                DetailLine(l.workAgreedOpen, inr(m.unconfirmedAgreed)),
              if (m.outstanding != '0.00')
                DetailLine(l.workOwed, inr(m.outstanding)),
              if (latest != null &&
                  row.latestDate != null &&
                  row.latestCost != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      l.workLatest,
                      latest,
                      businessDate(row.latestDate!),
                      inr(row.latestCost!),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
