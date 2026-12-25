import 'package:flutter/material.dart';

import '../../../core/widgets/empty_view.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/dashboard_controller.dart';
import '../models/dashboard_date_range.dart';
import '../models/dashboard_period.dart';
import '../models/schedule.dart';
import '../services/dashboard_date_range_service.dart';
import '../services/dashboard_service.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/dashboard_components.dart';

typedef OpenEvent = Future<void> Function(int id);

/// The same paged event list powers filtered operations, the calendar and
/// the event picker for financial entry. Picker searches include past events.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen(
    this.service, {
    required this.openEvent,
    this.date,
    this.period,
    this.status,
    this.staff,
    this.future = false,
    super.key,
  });
  final DashboardService service;
  final OpenEvent? openEvent;
  final DateTime? date;
  final EventPeriod? period;
  final String? status, staff;
  final bool future;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _page = DashboardSection<Schedule>();
  final _month = DashboardSection<Schedule>();
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late DateTime selected = widget.date ?? indiaToday();
  late bool calendar = widget.date != null;
  late bool future = widget.future;
  late EventPeriod? period = widget.period;
  late String status = widget.status ?? '', staff = widget.staff ?? '';
  DashboardDateRange? custom;
  String search = '';
  int offset = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _page.dispose();
    _month.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DateTime get start => DateTime.utc(selected.year, selected.month);
  DashboardDateRange? get range {
    if (calendar) return days(selected, selected);
    if (period == EventPeriod.custom) return custom;
    return period == null ? null : eventRange(period!, indiaToday());
  }

  ScheduleQuery _query(DashboardDateRange? range, int skip) => (
    range: range,
    offset: skip,
    status: status.isEmpty ? null : status,
    staff: staff.isEmpty ? null : staff,
    future: future,
    search: search,
  );
  Future<void> _load(
    DashboardSection<Schedule> section,
    ScheduleQuery query, {
    bool force = false,
  }) => section.read(query, () => widget.service.calendar(query), force: force);

  Future<void> _loadMonth({bool force = false}) => _load(
    _month,
    _query(days(start, DateTime.utc(start.year, start.month + 1, 0)), 0),
    force: force,
  );
  Future<void> _loadPage({bool force = false}) =>
      _load(_page, _query(range, offset), force: force);

  Future<void> _refresh({bool force = false, bool month = true}) async {
    await Future.wait([
      if (calendar && month) _loadMonth(force: force),
      _loadPage(force: force),
    ]);
  }

  void _change(VoidCallback update, {bool month = true}) {
    setState(() {
      offset = 0;
      update();
    });
    _refresh(month: month);
  }

  void _paginate(int delta) {
    final next = offset + delta;
    _change(() => offset = next, month: false);
    _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final picker = widget.openEvent == null;
    return Scaffold(
      appBar: AppBar(title: Text(picker ? l.dashSelect : l.dashCalendar)),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(14),
          children: [
            if (!picker)
              Wrap(
                spacing: 8,
                children: [
                  for (final grid in [true, false])
                    ChoiceChip(
                      label: Text(grid ? l.dashMonth : l.dashList),
                      selected: calendar == grid,
                      onSelected: (_) => _change(() {
                        calendar = grid;
                        if (!grid && period == null) {
                          period = EventPeriod.custom;
                          custom = days(
                            start,
                            DateTime.utc(start.year, start.month + 1, 0),
                          );
                        }
                      }),
                    ),
                ],
              ),
            if (picker) ...[
              TextField(
                controller: _search,
                maxLength: 255,
                decoration: InputDecoration(
                  labelText: l.dashSearch,
                  counterText: '',
                  suffixIcon: IconButton(
                    tooltip: material.searchFieldLabel,
                    icon: const Icon(Icons.search),
                    onPressed: () =>
                        _change(() => search = _search.text.trim()),
                  ),
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (s) => _change(() => search = s.trim()),
              ),
              sectionGap,
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!calendar)
                  ReportMenu<String>(
                    {
                      '': l.allTime,
                      EventPeriod.today.name: l.today,
                      EventPeriod.tomorrow.name: l.tomorrow,
                      EventPeriod.next7.name: l.dashNext7,
                      EventPeriod.next15.name: l.dashNext15,
                      EventPeriod.next30.name: l.dashNext30,
                      EventPeriod.thisMonth.name: l.thisMonth,
                      EventPeriod.nextMonth.name: l.dashNextMonth,
                      EventPeriod.custom.name: l.customRange,
                    },
                    period?.name ?? '',
                    (p) async {
                      if (p == EventPeriod.custom.name) {
                        final result = await chooseRange(
                          context,
                          calendar: true,
                        );
                        if (!mounted || result == null) return;
                        custom = result;
                      }
                      _change(
                        () => period = p.isEmpty
                            ? null
                            : EventPeriod.values.byName(p),
                      );
                    },
                  ),
                ReportMenu<String>(
                  {
                    '': l.dashAnyStatus,
                    'upcoming': l.upcoming,
                    'running': l.running,
                    'completed': l.completed,
                  },
                  status,
                  (v) => _change(() {
                    status = v;
                    if (v == 'completed') future = false;
                  }),
                  icon: Icons.filter_alt_outlined,
                  label: l.status,
                ),
                ReportMenu<String>(
                  {
                    '': l.dashAnyStaff,
                    'assigned': l.dashAssigned,
                    'unassigned': l.dashUnassigned,
                    'regular': l.dashRegular,
                    'serving': l.dashServing,
                    'repeat': l.dashRepeatFilter,
                  },
                  staff,
                  (v) => _change(() => staff = v),
                  icon: Icons.groups,
                  label: l.dashStaff,
                ),
              ],
            ),
            CheckboxListTile(
              value: future,
              contentPadding: EdgeInsets.zero,
              title: Text(l.dashOnlyFuture),
              onChanged: (v) => _change(() {
                future = v!;
                if (future && status == 'completed') status = '';
              }),
            ),
            if (calendar) ...[
              Row(
                children: [
                  IconButton(
                    tooltip: material.previousMonthTooltip,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: start == DateTime.utc(1900)
                        ? null
                        : () => _change(
                            () => selected = DateTime.utc(
                              start.year,
                              start.month - 1,
                            ),
                          ),
                  ),
                  Expanded(
                    child: Text(
                      dateLabel(context, start, pattern: 'MMMM yyyy'),
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: material.nextMonthTooltip,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: start == DateTime.utc(2100, 12)
                        ? null
                        : () => _change(
                            () => selected = DateTime.utc(
                              start.year,
                              start.month + 1,
                            ),
                          ),
                  ),
                ],
              ),
              SectionBody(
                _month,
                _loadMonth,
                (data) => CalendarGrid(
                  start,
                  data.markers,
                  (day) => _change(() => selected = day, month: false),
                  selected: selected,
                ),
              ),
              sectionGap,
            ],
            if (range case final span?)
              Text(
                rangeLabel(context, span),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            SectionBody(
              _page,
              _loadPage,
              (data) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${l.totalEvents} ${count(data.total)} · ${l.guests} ${count(data.guests)}',
                  ),
                  if (data.events.isEmpty) EmptyView(message: l.noEvents),
                  for (final event in data.events) ...[
                    EventRow(event, () async {
                      if (picker) {
                        Navigator.of(context).pop(event.id);
                      } else {
                        await widget.openEvent!(event.id);
                        if (mounted) {
                          offset = 0;
                          _refresh(force: true);
                        }
                      }
                    }),
                    const Divider(height: 1),
                  ],
                  if (offset > 0 || offset + data.events.length < data.total)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: material.previousPageTooltip,
                          icon: const Icon(Icons.chevron_left),
                          onPressed: offset == 0
                              ? null
                              : () => _paginate(-DashboardService.pageSize),
                        ),
                        Flexible(
                          child: Text(
                            '${count(offset + 1)}–${count(offset + data.events.length)} / ${count(data.total)}',
                          ),
                        ),
                        IconButton(
                          tooltip: material.nextPageTooltip,
                          icon: const Icon(Icons.chevron_right),
                          onPressed: offset + data.events.length >= data.total
                              ? null
                              : () => _paginate(DashboardService.pageSize),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
