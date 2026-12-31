import 'package:flutter/material.dart';

import '../../../core/design/app_radii.dart';
import '../../../core/design/app_spacing.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/models/analytics.dart';
import '../../dashboard/widgets/dashboard_components.dart'
    show count, dateLabel;
import '../../profitability/controllers/profitability_controller.dart';
import '../../workers/controllers/event_worker_controller.dart';
import '../../workers/models/serving.dart';
import '../../workers/widgets/workforce_display.dart'
    show businessTime, DetailLine;
import '../controllers/event_controller.dart';
import '../models/event.dart';
import 'event_actions.dart';
import 'event_card.dart';

class EventOverview extends StatefulWidget {
  const EventOverview({
    required this.event,
    required this.controller,
    required this.workers,
    required this.profit,
    required this.onAction,
    super.key,
  });
  final Event event;
  final EventController controller;
  final EventWorkerController? workers;
  final ProfitabilityController? profit;
  final ValueChanged<EventAction>? onAction;
  @override
  State<EventOverview> createState() => _EventOverviewState();
}

class _EventOverviewState extends State<EventOverview> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    await Future.wait([
      if (refresh) widget.controller.selectEvent(widget.event.id),
      if (widget.profit != null) widget.profit!.load(),
      if (widget.workers != null) widget.workers!.load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final event = widget.event;
    final theme = Theme.of(context);
    final action = widget.onAction;
    final primary = event.status.transitions.first;
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                event.title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              EventBadge(event.status),
            ],
          ),
          const SizedBox(height: 10),
          _Line(
            Icons.calendar_today_outlined,
            dateLabel(
              context,
              DateTime.parse(event.eventDate),
              pattern: 'EEE, d MMM yyyy',
            ),
          ),
          _Line(Icons.place_outlined, event.venue),
          if (action != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: () => action(primary),
                  icon: Icon(primary.icon, size: 19),
                  label: Text(primary.label(l)),
                ),
                OutlinedButton.icon(
                  onPressed: () => action(EventAction.edit),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(l.eventEdit),
                ),
                for (final extra in event.status.transitions.skip(1))
                  TextButton.icon(
                    onPressed: () => action(extra),
                    icon: Icon(extra.icon, size: 18),
                    label: Text(extra.label(l)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.medium),
          Text(
            l.eventInformation,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: Listenable.merge([widget.profit, widget.workers]),
            builder: (context, _) => _metrics(context),
          ),
          const SizedBox(height: AppSpacing.large),
          Text(l.eventRecord, style: theme.textTheme.titleSmall),
          const Divider(),
          DetailLine(l.eventId, '${event.id}'),
          DetailLine(l.createdAt, businessTime(event.createdAt)),
          DetailLine(l.updatedAt, businessTime(event.updatedAt)),
        ],
      ),
    );
  }

  Widget _metrics(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final p = widget.profit, w = widget.workers;
    final totals = p?.profitability;
    final loading = p?.isLoading == true || w?.isLoading == true;
    final failed =
        p?.error != null || w?.isStale == true || w?.servingFailed == true;
    final wages = w != null && w.hasLoaded && !w.servingFailed
        ? w.summary
        : null;
    final group = w?.group;
    String? amount(String? value) =>
        value == null ? null : Money(value).formatted;
    String? combined(String? regular, String? serving) => regular == null
        ? null
        : amount(
            fromPaise(
              wagePaise(regular) + (serving == null ? 0 : wagePaise(serving)),
            ),
          );
    final items = [
      (Icons.people_outline, l.guests, count(widget.event.guestCount)),
      if (w != null)
        (
          Icons.groups_outlined,
          l.eventAssigned,
          wages == null
              ? null
              : count(wages.totalWorkers + (group?.headcount ?? 0)),
        ),
      if (p != null) ...[
        (Icons.south_west_rounded, l.totalIncome, amount(totals?.totalIncome)),
        (
          Icons.north_east_rounded,
          l.totalExpenses,
          amount(totals?.totalExpenses),
        ),
        (Icons.insights_outlined, l.eventProfit, amount(totals?.netProfit)),
      ],
      if (w != null) ...[
        (
          Icons.payments_outlined,
          l.workSpent,
          combined(wages?.totalPaid, group?.paid),
        ),
        (
          Icons.schedule_outlined,
          l.servingOutstanding,
          combined(wages?.totalPending, group?.pending),
        ),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) const LinearProgressIndicator(),
        if (failed)
          TextButton.icon(
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh),
            label: Text(l.workStale),
          ),
        LayoutBuilder(
          builder: (context, box) {
            final columns =
                (box.maxWidth / MediaQuery.textScalerOf(context).scale(150))
                    .floor()
                    .clamp(1, 3);
            final width = (box.maxWidth - 10 * (columns - 1)) / columns;
            final theme = Theme.of(context);
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final item in items)
                  Container(
                    width:
                        columns == 2 &&
                            p != null &&
                            w != null &&
                            item.$1 == Icons.insights_outlined
                        ? box.maxWidth
                        : width,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: item.$1 == Icons.insights_outlined
                          ? theme.colorScheme.primaryContainer.withValues(
                              alpha: 0.28,
                            )
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              item.$1,
                              color: theme.colorScheme.primary,
                              size: 17,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.$2,
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.$3 ?? (loading ? l.loading : l.eventUnavailable),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        if (totals?.hasEstimates == true)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.workCostNote),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.value);
  final IconData icon;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Icon(
          icon,
          size: 19,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
