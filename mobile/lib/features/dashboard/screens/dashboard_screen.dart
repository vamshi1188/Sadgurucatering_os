import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/design/app_colors.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/dashboard_controller.dart';
import '../models/dashboard_period.dart';
import '../models/schedule.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/dashboard_components.dart';
import '../widgets/financial_panels.dart';
import 'calendar_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.controller,
    required this.openEvent,
    required this.openWorkers,
    this.onAction,
    super.key,
  });
  final DashboardController controller;
  final OpenEvent openEvent;
  final VoidCallback openWorkers;
  final ValueChanged<DashboardAction>? onAction;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  DashboardController get c => widget.controller;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDay(force: true);
  }

  void _loadDay({bool force = false}) {
    _midnight?.cancel();
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    final next = DateTime.utc(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now), _loadDay);
    c.load(force: force);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadDay();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  void _calendar({
    DateTime? date,
    EventPeriod? period,
    String? status,
    String? staff,
    bool future = false,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CalendarScreen(
        c.service,
        openEvent: widget.openEvent,
        date: date,
        period: period,
        status: status,
        staff: staff,
        future: future,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    void today({String? status, String? staff}) =>
        _calendar(period: EventPeriod.today, status: status, staff: staff);
    return RefreshIndicator(
      onRefresh: c.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
            child: ListenableBuilder(
              listenable: c.operations,
              builder: (context, _) => Text(
                dateLabel(context, c.today, pattern: 'EEEE, d MMMM yyyy'),
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: secondaryText),
              ),
            ),
          ),
          FinancialPanel(c),
          if (widget.onAction case final action?) ...[
            sectionGap,
            _Actions(action),
          ],
          sectionGap,
          Panel(
            title: l.dashToday,
            icon: Icons.today,
            children: [
              SectionBody(
                c.operations,
                c.loadOperations,
                (summary) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FlowGrid([
                      Figure(l.totalEvents, count(summary.total), onTap: today),
                      Figure(
                        l.upcoming,
                        count(summary.upcoming),
                        onTap: () => today(status: 'upcoming'),
                      ),
                      Figure(
                        l.running,
                        count(summary.running),
                        onTap: () => today(status: 'running'),
                      ),
                      Figure(
                        l.completed,
                        count(summary.completed),
                        color: successColor,
                        onTap: () => today(status: 'completed'),
                      ),
                    ]),
                    InfoLine(l.guests, count(summary.guests), onTap: today),
                    InfoLine(
                      l.dashUnique,
                      count(summary.unique),
                      onTap: () => today(staff: 'regular'),
                    ),
                    InfoLine(
                      l.dashRegular,
                      count(summary.regular),
                      onTap: () => today(staff: 'regular'),
                    ),
                    InfoLine(
                      l.dashServing,
                      count(summary.serving),
                      onTap: () => today(staff: 'serving'),
                    ),
                    InfoLine(
                      l.dashAssigned,
                      count(summary.assigned),
                      onTap: () => today(staff: 'assigned'),
                    ),
                    InfoLine(
                      l.dashUnassigned,
                      count(summary.unassigned),
                      onTap: () => today(staff: 'unassigned'),
                    ),
                    if (summary.repeat > 0)
                      InfoLine(
                        l.dashRepeat,
                        count(summary.repeat),
                        onTap: () => today(staff: 'repeat'),
                      ),
                    const Divider(),
                    Text(
                      l.dashSchedule,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (summary.events.isEmpty) EmptyView(message: l.noEvents),
                    for (final event in summary.events.take(3))
                      EventRow(event, () => widget.openEvent(event.id)),
                    TextButton(onPressed: today, child: Text(l.dashAllEvents)),
                  ],
                ),
              ),
            ],
          ),
          sectionGap,
          Panel(
            title: l.upcomingEvents,
            icon: Icons.calendar_month_outlined,
            children: [
              SectionBody(c.upcoming, c.loadUpcoming, (summary) {
                final tomorrow = c.today.add(const Duration(days: 1));
                Widget item(
                  String title,
                  DayCount day,
                  EventPeriod period,
                ) => InfoLine(
                  title,
                  '${l.totalEvents} ${count(day.events)} · ${l.guests} ${count(day.guests)}',
                  onTap: () => _calendar(period: period, future: true),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CalendarGrid(
                      tomorrow,
                      summary.markers,
                      (day) => _calendar(date: day, future: true),
                    ),
                    item(l.tomorrow, summary.tomorrow, EventPeriod.tomorrow),
                    item(l.dashNext7, summary.week, EventPeriod.next7),
                    item(l.dashNext30, summary.month, EventPeriod.next30),
                  ],
                );
              }),
              OutlinedButton.icon(
                onPressed: () => _calendar(date: c.today),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(l.dashOpenCalendar),
              ),
            ],
          ),
          sectionGap,
          PerformancePanel(c),
          sectionGap,
          LabourPanel(c, widget.openWorkers),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions(this.onAction);
  final ValueChanged<DashboardAction> onAction;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    Widget item(DashboardAction action, String label, IconData icon) {
      final primary = action == DashboardAction.newEvent;
      return Material(
        color: primary ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onAction(action),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Column(
              children: [
                Icon(icon, color: primary ? Colors.white : AppColors.primary),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: primary ? Colors.white : AppColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: l.dashActions,
      child: FlowGrid(
        [
          item(
            DashboardAction.newEvent,
            l.dashNewEvent,
            Icons.add_box_outlined,
          ),
          item(DashboardAction.income, l.addIncome, Icons.south_west),
          item(DashboardAction.expense, l.addExpense, Icons.north_east),
          item(
            DashboardAction.payment,
            l.dashPayWorker,
            Icons.payments_outlined,
          ),
        ],
        minWidth: 71,
        maxColumns: 4,
      ),
    );
  }
}
