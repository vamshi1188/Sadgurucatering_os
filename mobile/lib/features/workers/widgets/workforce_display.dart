import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../localization/app_localizations.dart';
import '../models/worker.dart';
import '../models/workforce_report.dart';

String inr(String decimal) {
  final parts = decimal.split('.');
  final whole = parts.first;
  final split = whole.length - 3;
  final groups = <String>[];
  for (int i = 0; i < split;) {
    final length = (split - i).isOdd ? 1 : 2;
    groups.add(whole.substring(i, i + length));
    i += length;
  }
  groups.add(whole.substring(split > 0 ? split : 0));
  return '₹${groups.join(',')}.${parts.last}';
}

DateTime indiaTime(DateTime date) =>
    date.toUtc().add(const Duration(hours: 5, minutes: 30));
String businessTime(DateTime timestamp) =>
    DateFormat('dd-MM-yyyy HH:mm').format(indiaTime(timestamp));
String businessDate(String date) =>
    DateFormat('dd-MM-yyyy').format(DateTime.parse(date));

String methodName(AppLocalizations l, WorkerPaymentMethod method) =>
    switch (method) {
      WorkerPaymentMethod.cash => l.methodCash,
      WorkerPaymentMethod.upi => l.methodUPI,
      WorkerPaymentMethod.bankTransfer => l.methodBank,
      WorkerPaymentMethod.other => l.methodOther,
    };

String statusName(AppLocalizations l, WorkerPaymentStatus status) =>
    switch (status) {
      WorkerPaymentStatus.paid => l.workPaidStatus,
      WorkerPaymentStatus.partial => l.workPartialStatus,
      WorkerPaymentStatus.notConfirmed => l.workNotConfirmed,
      WorkerPaymentStatus.unpaid => l.workUnpaidStatus,
    };

class DetailLine extends StatelessWidget {
  const DetailLine(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 4,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class ReportSelect<T> extends StatelessWidget {
  const ReportSelect(
    this.label,
    this.value,
    this.choices,
    this.change, {
    super.key,
  });
  final String label;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> change;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    key: ValueKey((label, value)),
    initialValue: value,
    isExpanded: true,
    itemHeight: null,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      isDense: true,
    ),
    items: [
      for (final entry in choices.entries)
        DropdownMenuItem(
          value: entry.key,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(entry.value, softWrap: true),
          ),
        ),
    ],
    onChanged: (next) {
      if (next != null) change(next);
    },
  );
}

Map<WorkPeriod, String> periodNames(AppLocalizations l) => {
  WorkPeriod.today: l.today,
  WorkPeriod.thisWeek: l.thisWeek,
  WorkPeriod.thisMonth: l.thisMonth,
  WorkPeriod.thisYear: l.thisYear,
  WorkPeriod.allTime: l.allTime,
  WorkPeriod.lastWeek: l.lastWeek,
  WorkPeriod.lastMonth: l.lastMonth,
  WorkPeriod.lastYear: l.lastYear,
  WorkPeriod.custom: l.customRange,
};

class WageBar extends StatelessWidget {
  const WageBar(this.amount, this.peak, {super.key});
  final String amount;
  final double peak;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LinearProgressIndicator(
      value: peak == 0 ? 0 : (double.parse(amount) / peak).clamp(0, 1),
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      minHeight: 6,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}

class PeriodEarningsChart extends StatelessWidget {
  const PeriodEarningsChart(this.earnings, {super.key});
  final Map<WorkPeriod, String> earnings;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final names = periodNames(l);
    final lifetime = earnings[WorkPeriod.allTime]!;
    final peak = max(
      double.parse(earnings[WorkPeriod.thisYear]!),
      double.parse(earnings[WorkPeriod.thisWeek]!),
    );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.workLifetimeEarned, style: theme.textTheme.labelLarge),
            Text(
              inr(lifetime),
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            for (final entry in earnings.entries)
              if (entry.key != WorkPeriod.allTime) ...[
                const SizedBox(height: 8),
                DetailLine(names[entry.key]!, inr(entry.value)),
                WageBar(entry.value, peak),
              ],
          ],
        ),
      ),
    );
  }
}

class PayrollOverview extends StatelessWidget {
  const PayrollOverview(this.report, {super.key});
  final WorkforceSummary report;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    final m = report.metrics;
    final global = report.worker == null;
    Widget number(String title, String amount) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        Text(
          amount,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: theme.colorScheme.primaryContainer,
            padding: const EdgeInsets.all(16),
            child: DefaultTextStyle(
              style: theme.textTheme.bodySmall!.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(global ? l.workSpent : l.workEarned),
                  Text(
                    inr(global ? m.cash : m.earned),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: number(
                          global ? l.workEarned : l.workPaid,
                          inr(global ? m.earned : m.allocated),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: number(l.workOwed, inr(m.outstanding))),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (m.unconfirmed > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  DetailLine(l.workAgreedOpen, inr(m.unconfirmedAgreed)),
                  DetailLine(l.workCost, inr(report.wageCost)),
                ],
              ),
            ),
          ExpansionTile(
            title: Text(l.workDetails),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              DetailLine(l.workCash, inr(m.cash)),
              DetailLine(l.workPaid, inr(m.allocated)),
              DetailLine(l.workLifetime, inr(m.allOutstanding)),
              if (global) DetailLine(l.workRegistered, '${report.total}'),
              DetailLine(
                global ? l.assignedEvents : l.workedEvents,
                '${global ? m.assigned : m.worked}',
              ),
              if (global) ...[
                Text(l.workRegistered, style: theme.textTheme.titleSmall),
                DetailLine(l.active, '${report.active}'),
                DetailLine(l.inactive, '${report.inactive}'),
                const Divider(),
                DetailLine(l.workAssigned, '${m.assignedWorkers}'),
                DetailLine(l.workConfirmed, '${m.workedWorkers}'),
                DetailLine(l.workedEvents, '${m.worked}'),
              ] else
                DetailLine(l.assignedEvents, '${m.assigned}'),
              DetailLine(l.workAssignments, '${m.assignments}'),
              DetailLine(l.workConfirmedCount, '${m.confirmed}'),
              DetailLine(l.workAgreed, inr(m.agreed)),
              DetailLine(l.workAverage, inr(m.average)),
              DetailLine(l.workHighest, inr(m.highest)),
              DetailLine(l.workOpen, '${m.unconfirmed}'),

              const Divider(),
              Text(l.workScope, style: theme.textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

/// Only relative bar lengths use floating point. Labels retain the exact strings.
class EarningsChart extends StatelessWidget {
  const EarningsChart(this.report, {super.key});
  final ReportPage report;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final points = report.items.cast<EarningsBucket>();
    final peak = points
        .expand((b) => [b.cash, b.earned])
        .map(double.parse)
        .fold<double>(0, (a, b) => a > b ? a : b);
    final dates = DateFormat(switch (report.interval) {
      'day' => 'd MMM yyyy',
      'month' => 'MMM yyyy',
      _ => 'yyyy',
    }, l.localeName);
    Widget bar(String label, String amount, Color color) => Semantics(
      label: '$label ${inr(amount)}',
      child: ExcludeSemantics(
        child: Column(
          children: [
            DetailLine(label, inr(amount)),
            LinearProgressIndicator(
              color: color,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              value: peak == 0 ? 0 : double.parse(amount) / peak,
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final point in points)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dates.format(DateTime.parse(point.start)),
                  style: theme.textTheme.titleSmall,
                ),
                bar(l.workEarned, point.earned, theme.colorScheme.primary),
                bar(l.workCash, point.cash, theme.colorScheme.tertiary),
              ],
            ),
          ),
      ],
    );
  }
}

String fundingLabel(AppLocalizations l, String payer) => switch (payer) {
  'me' => l.personalMe,
  'dad' => l.personalDad,
  'business' => l.servingBusiness,
  _ => '—',
};
