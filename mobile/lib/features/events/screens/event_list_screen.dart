import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_radii.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import '../../dashboard/widgets/dashboard_components.dart'
    show chooseRange, count, rangeLabel;
import '../controllers/event_controller.dart';
import '../models/event.dart';
import '../models/event_query.dart';
import '../models/event_status.dart';
import '../widgets/event_actions.dart';
import '../widgets/event_list.dart';

class EventListScreen extends StatefulWidget {
  const EventListScreen({
    required this.controller,
    this.onEventTap,
    this.onCreateEvent,
    this.onCalendar,
    this.canEdit = false,
    super.key,
  });
  final EventController controller;
  final ValueChanged<Event>? onEventTap;
  final VoidCallback? onCreateEvent, onCalendar;
  final bool canEdit;
  @override
  State<EventListScreen> createState() => _EventListScreenState();
}

class _EventListScreenState extends State<EventListScreen>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  EventQuery _query = EventQuery();
  Timer? _midnight;
  @override
  void initState() {
    super.initState();
    widget.controller.load();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  void _schedule() {
    _midnight?.cancel();
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    _midnight = Timer(
      DateTime.utc(now.year, now.month, now.day + 1).difference(now),
      () {
        if (mounted) setState(_schedule);
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_schedule);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _dates(EventDates dates) async {
    if (dates == EventDates.custom) {
      final selected = await chooseRange(context);
      if (!mounted || selected == null) return;
      _query.custom = selected;
    }
    setState(() => _query.dates = dates);
  }

  void _reset() {
    _search.clear();
    setState(() => _query = EventQuery());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final all = c.events;
        if (all.isEmpty && c.isLoading) return LoadingView(message: l.loading);
        final error = c.listError;
        if (all.isEmpty && error != null) {
          return ErrorView(
            message: localizedAppErrorMessage(l, error),
            retryLabel: l.retry,
            onRetry: error.retryable ? c.retry : null,
          );
        }
        final today = indiaToday();
        final events = _query.apply(all, today);
        return RefreshIndicator(
          onRefresh: c.refresh,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(l, all.length),
                      if (c.isMutating) const LinearProgressIndicator(),
                      if (error != null)
                        TextButton.icon(
                          onPressed: c.retry,
                          icon: const Icon(Icons.refresh),
                          label: Text(l.eventStale),
                        ),
                      if (all.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _summary(l, all),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _search,
                          onChanged: (v) => setState(() => _query.search = v),
                          decoration: InputDecoration(
                            hintText: l.eventSearch,
                            prefixIcon: const Icon(Icons.search),
                            isDense: true,
                            suffixIcon: _query.search.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: l.eventClear,
                                    onPressed: () {
                                      _search.clear();
                                      setState(() => _query.search = '');
                                    },
                                    icon: const Icon(Icons.close),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final status in [
                                null,
                                ...EventStatus.values,
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    showCheckmark: false,
                                    label: Text(status?.label(l) ?? l.workAll),
                                    selected: _query.status == status,
                                    onSelected: (_) =>
                                        setState(() => _query.status = status),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        _controls(l),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.eventResults(
                                  count(events.length),
                                  count(all.length),
                                ),
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            ),
                            if (_query.active)
                              Flexible(
                                child: TextButton(
                                  onPressed: _reset,
                                  child: Text(l.eventReset),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (all.isEmpty || events.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.large,
                          ),
                          child: EmptyView(
                            message: all.isEmpty
                                ? l.noEvents
                                : l.eventNoMatches,
                          ),
                        ),
                      if (all.isEmpty && _query.active)
                        TextButton(
                          onPressed: _reset,
                          child: Text(l.eventReset),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                sliver: EventList(
                  events: events,
                  today: today,
                  query: _query,
                  canEdit: widget.canEdit,
                  onAction: c.isMutating
                      ? null
                      : (event, action) => manageEvent(
                          this.context,
                          c,
                          event,
                          action,
                          canEdit: widget.canEdit,
                          view: widget.onEventTap,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(AppLocalizations l, int total) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l.events,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadii.medium),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              child: Text(
                count(total),
                key: const ValueKey('event-count'),
                semanticsLabel: '${l.totalEvents} ${count(total)}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.onCalendar != null)
              IconButton(
                tooltip: l.dashOpenCalendar,
                onPressed: widget.onCalendar,
                icon: const Icon(Icons.calendar_month_outlined),
              ),
            if (widget.onCreateEvent != null)
              FilledButton.icon(
                onPressed: widget.controller.isMutating
                    ? null
                    : widget.onCreateEvent,
                icon: const Icon(Icons.add, size: 19),
                label: Text(l.createEvent),
              ),
          ],
        ),
      ],
    );
  }

  Widget _summary(AppLocalizations l, List<Event> all) {
    final theme = Theme.of(context);
    Widget tile(EventStatus status) {
      final color = status.color(context);
      final selected = _query.status == status;
      return Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: Color.alphaBlend(
            color.withValues(alpha: selected ? .12 : .04),
            theme.colorScheme.surface,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.medium),
            side: BorderSide(
              color: color.withValues(alpha: selected ? 1 : .18),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () =>
                setState(() => _query.status = selected ? null : status),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    count(all.where((e) => e.status == status).length),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    status.label(l),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - 16) / 3;
        final wideText = MediaQuery.textScalerOf(context).scale(12) * 7 > width;
        final row = Row(
          children: [
            for (final status in EventStatus.values) ...[
              if (status.index > 0) const SizedBox(width: 8),
              SizedBox(
                width: wideText
                    ? MediaQuery.textScalerOf(context).scale(12) * 8
                    : width,
                child: tile(status),
              ),
            ],
          ],
        );
        return wideText
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: row,
              )
            : row;
      },
    );
  }

  Widget _controls(AppLocalizations l) {
    final dates = {
      EventDates.all: l.eventAllDates,
      EventDates.today: l.today,
      EventDates.tomorrow: l.tomorrow,
      EventDates.week: l.thisWeek,
      EventDates.month: l.thisMonth,
      EventDates.lastMonth: l.lastMonth,
      EventDates.year: l.thisYear,
      EventDates.custom: l.customRange,
    };
    final sorts = {
      EventSort.recommended: l.eventRecommended,
      EventSort.newest: l.eventNewest,
      EventSort.oldest: l.eventOldest,
      EventSort.recent: l.eventRecent,
      EventSort.guests: l.eventLargest,
      EventSort.name: l.eventNameSort,
    };
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      children: [
        _FilterMenu(
          dates,
          _query.dates,
          _dates,
          Icons.date_range_outlined,
          l.eventDate,
          caption: _query.dates == EventDates.custom
              ? rangeLabel(context, _query.custom!)
              : null,
        ),
        _FilterMenu(
          sorts,
          _query.sort,
          (v) => setState(() => _query.sort = v),
          Icons.sort_rounded,
          l.eventSort,
        ),
      ],
    );
  }
}

class _FilterMenu<T> extends StatelessWidget {
  const _FilterMenu(
    this.options,
    this.selected,
    this.onChanged,
    this.icon,
    this.tooltip, {
    this.caption,
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final IconData icon;
  final String tooltip;
  final String? caption;
  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    initialValue: selected,
    tooltip: tooltip,
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final item in options.entries)
        PopupMenuItem(value: item.key, child: Text(item.value)),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              caption ?? options[selected]!,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          const Icon(Icons.expand_more, size: 18),
        ],
      ),
    ),
  );
}
