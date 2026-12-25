import 'package:flutter/material.dart';

import '../../../core/design/app_colors.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/dashboard_controller.dart';
import '../models/analytics.dart';
import '../models/dashboard_period.dart';
import 'dashboard_components.dart';
import 'trend_chart.dart';

class FinancialPanel extends StatefulWidget {
  const FinancialPanel(this.controller, {super.key, this.details = false});
  final DashboardController controller;
  final bool details;
  @override
  State<FinancialPanel> createState() => _FinancialPanelState();
}

class _FinancialPanelState extends State<FinancialPanel> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = widget.controller;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: c.financial,
      builder: (context, _) {
        final event = c.basis == Basis.event;
        final title = event ? l.dashEventProfit : l.dashActivity;
        return Panel(
          title: title,
          icon: Icons.insights,
          action: PeriodMenu(
            c.financialFilter,
            c.selectFinancialPeriod,
            key: const ValueKey('financial-filter'),
          ),
          children: [
            if (widget.details)
              Wrap(
                spacing: 6,
                children: [
                  for (final b in Basis.values)
                    ChoiceChip(
                      label: Text(
                        b == Basis.event
                            ? l.dashEventBasis
                            : l.dashTransactionBasis,
                      ),
                      selected: b == c.basis,
                      onSelected: (_) => c.selectBasis(b),
                    ),
                ],
              ),
            SectionBody(c.financial, c.loadFinancial, (report) {
              final current = report.current;
              final profit = current.amounts[Metric.profit]!;
              final label = event ? l.dashEventBasis : l.dashTransactionBasis;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '$label · ${rangeLabel(context, current.range)}',
                    style: text.bodySmall?.copyWith(color: secondaryText),
                  ),
                  if (!event) Text(l.dashActivityNote, style: text.bodySmall),
                  if (!event) Text(l.dashDifference, style: text.labelMedium),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        profit.formatted,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: profit.negative
                              ? AppColors.error
                              : successColor,
                        ),
                      ),
                      if (event)
                        Text(
                          '${l.dashMargin}  ${percent(current.margin)}',
                          style: text.labelMedium,
                        ),
                    ],
                  ),
                  if (report.change case final change?) ...[
                    Text(
                      '${l.dashDelta}  ${change.amounts[Metric.profit]!.signed}  ·  ${percent(change.percentages[Metric.profit])}',
                      style: text.labelLarge,
                    ),
                    if (report.previous case final previous?)
                      Text(
                        '${l.dashPrevious}  ${rangeLabel(context, previous.range)}',
                        style: text.bodySmall,
                      ),
                  ],
                  const SizedBox(height: 10),
                  FlowGrid([
                    for (final m in [Metric.income, Metric.expenses])
                      Figure(
                        metricLabel(l, c.basis, m),
                        current.amounts[m]!.formatted,
                      ),
                  ]),
                  if (!current.estimated.zero) ...[
                    InfoLine(
                      l.dashEstimated,
                      current.estimated.formatted,
                      color: dueColor,
                    ),
                    Text(
                      l.workCostNote,
                      style: text.bodySmall?.copyWith(color: dueColor),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (widget.details)
                    Text(l.dashTrends, style: text.titleMedium),
                  TrendChart(report, c.basis, compact: !widget.details),
                  if (widget.details || expanded) _Breakdown(report, c.basis),
                  if (!widget.details)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        if (report.previous != null)
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => expanded = !expanded),
                            icon: Icon(
                              expanded ? Icons.expand_less : Icons.expand_more,
                            ),
                            label: Text(expanded ? l.dashHide : l.dashDetails),
                          ),
                        TextButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _AnalyticsScreen(c),
                            ),
                          ),
                          icon: const Icon(Icons.arrow_forward),
                          iconAlignment: IconAlignment.end,
                          label: Text(l.dashAnalytics),
                        ),
                      ],
                    ),
                ],
              );
            }),
          ],
        );
      },
    );
  }
}

class _AnalyticsScreen extends StatelessWidget {
  const _AnalyticsScreen(this.controller);
  final DashboardController controller;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context)!.dashAnalytics)),
    body: RefreshIndicator(
      onRefresh: () async => Future.wait([
        controller.loadFinancial(),
        controller.loadPerformance(),
      ]),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          FinancialPanel(controller, details: true),
          sectionGap,
          PerformancePanel(controller),
        ],
      ),
    ),
  );
}

class PerformancePanel extends StatelessWidget {
  const PerformancePanel(this.controller, {super.key});
  final DashboardController controller;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller.performance,
      builder: (context, _) => Panel(
        title: l.dashComparison,
        icon: Icons.compare_arrows,
        action: ReportMenu<Comparison>(
          {
            Comparison.wow: l.dashWow,
            Comparison.mom: l.dashMom,
            Comparison.yoy: l.dashYoy,
          },
          controller.comparison,
          controller.selectComparison,
          icon: Icons.timeline,
          label: l.dashComparison,
        ),
        children: [
          Text(
            controller.basis == Basis.event
                ? l.dashEventBasis
                : l.dashTransactionBasis,
          ),
          SectionBody(
            controller.performance,
            controller.loadPerformance,
            (report) => _Breakdown(report, controller.basis),
          ),
        ],
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown(this.report, this.basis);
  final Analytics report;
  final Basis basis;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final previous = report.previous, change = report.change;
    if (previous == null || change == null) return const SizedBox.shrink();
    final current = report.current;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        InfoLine(l.dashCurrent, rangeLabel(context, current.range)),
        InfoLine(l.dashPrevious, rangeLabel(context, previous.range)),
        if (!previous.estimated.zero || !current.estimated.zero)
          Text(
            l.workCostNote,
            style: text.bodySmall?.copyWith(color: dueColor),
          ),
        for (final m in Metric.values) ...[
          const Divider(),
          Text(metricLabel(l, basis, m), style: text.titleSmall),
          InfoLine(l.dashCurrent, current.amounts[m]!.formatted),
          InfoLine(l.dashPrevious, previous.amounts[m]!.formatted),
          InfoLine(
            l.dashDelta,
            '${change.amounts[m]!.signed}  ·  ${percent(change.percentages[m])}',
            color: change.amounts[m]!.zero
                ? null
                : change.amounts[m]!.negative == (m == Metric.expenses)
                ? successColor
                : AppColors.error,
          ),
        ],
        if (change.percentages.containsValue(null))
          Text(l.dashBaseNote, style: text.bodySmall),
      ],
    );
  }
}

class LabourPanel extends StatelessWidget {
  const LabourPanel(this.controller, this.openWorkers, {super.key});
  final DashboardController controller;
  final VoidCallback openWorkers;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller.workforce,
      builder: (context, _) => Panel(
        title: l.dashWorkforce,
        icon: Icons.groups_rounded,
        action: PeriodMenu(
          controller.workforceFilter,
          controller.selectWorkforcePeriod,
        ),
        children: [
          SectionBody(
            controller.workforce,
            controller.loadWorkforce,
            (report) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  rangeLabel(context, report.range),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                FlowGrid([
                  Figure(l.dashCost, report.cost.formatted),
                  Figure(
                    l.workOutstanding,
                    report.outstanding.formatted,
                    color: dueColor,
                  ),
                ]),
                InfoLine(
                  l.dashSettled,
                  percent(report.settled),
                  color: successColor,
                ),
                if (report.settled case final progress?)
                  LinearProgressIndicator(
                    value: (double.parse(progress) / 100).clamp(0, 1),
                    color: successColor,
                  ),
                InfoLine(l.dashConfirmed, report.confirmed.formatted),
                InfoLine(l.dashEstimated, report.estimated.formatted),
                InfoLine(l.workOpen, count(report.unconfirmed)),
                InfoLine(l.workPaid, report.allocated.formatted),
                InfoLine(l.workCash, report.paid.formatted),
                const Divider(),
                InfoLine(l.assignedEvents, count(report.events)),
                InfoLine(l.dashActive, count(report.active)),
                InfoLine(l.workConfirmed, count(report.worked)),
                InfoLine(l.dashRegular, count(report.regular)),
                InfoLine(l.dashServing, count(report.serving)),
                InfoLine(l.dashRegularWages, report.regularWages.formatted),
                InfoLine(l.dashServingWages, report.servingWages.formatted),
                Text(l.workScope, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: openWorkers,
            icon: const Icon(Icons.groups),
            label: Text(l.dashOpenWorkers),
          ),
        ],
      ),
    );
  }
}
