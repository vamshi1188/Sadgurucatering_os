import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/event_worker_controller.dart';
import '../controllers/payment_recovery.dart';
import '../controllers/worker_controller.dart';
import '../controllers/workforce_controller.dart';
import '../models/worker.dart';
import '../models/workforce_report.dart';
import '../services/worker_service_contract.dart';
import '../widgets/workforce_cards.dart';
import '../widgets/serving_reports.dart';
import '../widgets/payment_recovery_notice.dart';
import '../widgets/workforce_display.dart';
import 'worker_directory_screen.dart';
import 'worker_payment_screen.dart';

/// Dashboard and profile share date selection, reporting states and history.
class WorkforceScreen extends StatefulWidget {
  const WorkforceScreen({
    required this.controller,
    required this.workers,
    required this.openEvent,
    required this.recovery,
    super.key,
  });
  final WorkforceController controller;
  final WorkerServiceContract workers;
  final Future<void> Function(int) openEvent;
  final PaymentRecovery? recovery;

  @override
  State<WorkforceScreen> createState() => _WorkforceScreenState();
}

class _WorkforceScreenState extends State<WorkforceScreen> {
  WorkforceController get c => widget.controller;
  bool get owner => widget.recovery != null;
  bool get profile => c.workerId != null;
  final _search = TextEditingController();
  Timer? _timer;
  bool _opening = false;
  WorkforceCategory category = WorkforceCategory.regular;
  bool get regular => category == WorkforceCategory.regular;

  @override
  void initState() {
    super.initState();
    _search.text = c.search;
    c.refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    if (profile) c.dispose();
    super.dispose();
  }

  Future<void> _form([Worker? worker]) async {
    if (!owner) return;
    final directory = WorkerController(widget.workers);
    final result = await showDialog<Worker>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WorkerFormDialog(controller: directory, worker: worker),
    );
    directory.dispose();
    if (result == null || !mounted) return;
    final l = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(worker == null ? l.workerRegistered : l.workerUpdated),
      ),
    );
    await c.refresh();
  }

  Future<void> _profile(Worker worker, {bool unpaid = false}) async {
    final controller = WorkerProfileController(
      c.service,
      worker.id,
      c.range,
      outstanding: unpaid,
    );
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkforceScreen(
          controller: controller,
          workers: widget.workers,
          openEvent: widget.openEvent,
          recovery: widget.recovery,
        ),
      ),
    );
    if (mounted) await c.refresh();
  }

  Future<void> _workspace(int eventId) async {
    await widget.openEvent(eventId);
    if (mounted) await c.refresh();
  }

  Future<void> _payment(EventWorker assignment) async {
    if (!owner || _opening) return;
    setState(() => _opening = true);
    final controller = EventWorkerController(
      eventId: assignment.eventId,
      service: widget.workers,
      recovery: widget.recovery,
    );
    try {
      await controller.load();
      if (!mounted) return;
      final current = controller.findAssignment(assignment.id);
      if (current == null ||
          !current.canRecordPayment ||
          controller.isStale ||
          controller.paymentBlocked) {
        final l = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              controller.paymentBlocked ? l.workRecoveryHint : l.workStale,
            ),
          ),
        );
        return;
      }
      final route = MaterialPageRoute<WorkerPayment>(
        builder: (_) => WorkerPaymentScreen(
          controller: controller,
          assignment: current,
          canEdit: true,
        ),
      );
      final payment = await Navigator.push(context, route);
      await route.completed;
      if (payment != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.workSuccess)),
        );
      }
    } finally {
      controller.dispose();
      if (mounted) {
        setState(() => _opening = false);
        await c.refresh();
      }
    }
  }

  void _select(WorkSection value) {
    if (c.section == value) return;
    _timer?.cancel();
    _search.clear();
    c.select(value);
  }

  Map<WorkSection, String> _reports(AppLocalizations l) => profile
      ? {
          WorkSection.overview: l.eventOverview,
          WorkSection.events: l.workHistory,
          WorkSection.payments: l.workPaymentHistory,
          WorkSection.earnings: l.workAnalytics,
        }
      : {
          WorkSection.directory: l.workerDirectory,
          WorkSection.outstanding: l.workOutstanding,
          WorkSection.rankings: l.workRankings,
          WorkSection.earnings: l.workAnalytics,
          WorkSection.activity: l.workActivity,
          WorkSection.unconfirmed: l.workUnconfirmed,
        };

  Future<void> _choosePeriod(WorkPeriod period) async {
    if (period != WorkPeriod.custom) {
      await c.changePeriod(periodRange(period));
      return;
    }
    final now = indiaTime(DateTime.now());
    final dates = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      currentDate: DateTime(now.year, now.month, now.day),
      initialDateRange: c.range.from == null
          ? null
          : DateTimeRange(
              start: DateTime.parse(c.range.from!),
              end: DateTime.parse(c.range.to!),
            ),
    );
    if (!mounted || dates == null) return;
    String day(DateTime date) => DateFormat('yyyy-MM-dd', 'en').format(date);
    await c.changePeriod((
      period: period,
      from: day(dates.start),
      to: day(dates.end),
    ));
  }

  Future<void> _showFilter() async {
    final l = AppLocalizations.of(context)!;
    final names = periodNames(l);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) {
              Widget periodOption(WorkPeriod period) => ListTile(
                title: Text(names[period]!),
                selected: c.range.period == period,
                trailing: c.range.period == period
                    ? const Icon(Icons.check)
                    : null,
                onTap: () {
                  Navigator.pop(sheet);
                  _choosePeriod(period);
                },
              );
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.workPeriod,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final p in names.keys.take(5)) periodOption(p),
                  ExpansionTile(
                    title: Text(l.workMore),
                    children: [
                      for (final p in names.keys.skip(5)) periodOption(p),
                      if (regular)
                        for (final option in _filters(l))
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: option,
                          ),
                    ],
                  ),
                  if (!profile && regular)
                    ExpansionTile(
                      title: Text(l.workReports),
                      children: [
                        for (final e in _reports(l).entries)
                          ListTile(
                            title: Text(e.value),
                            selected: c.section == e.key,
                            onTap: () {
                              Navigator.pop(sheet);
                              _select(e.key);
                            },
                          ),
                      ],
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.pop(sheet),
                      child: Text(
                        MaterialLocalizations.of(context).closeButtonLabel,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sections(AppLocalizations l) {
    final sections = _reports(l);
    return Wrap(
      spacing: 8,
      children: [
        for (final e in sections.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: c.section == e.key,
            onSelected: (_) => _select(e.key),
          ),
      ],
    );
  }

  List<Widget> _filters(AppLocalizations l) {
    final directory = c.section == WorkSection.directory;
    final due = c.section == WorkSection.outstanding;
    final ranking = c.section == WorkSection.rankings;
    return [
      if (directory || due)
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: l.searchWorkers,
            hintText: l.workerHint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear),
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
              onPressed: () {
                _timer?.cancel();
                _search.clear();
                c.refine(search: '');
              },
            ),
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) {
            _timer?.cancel();
            _timer = Timer(
              const Duration(milliseconds: 300),
              () => c.refine(search: value),
            );
          },
          onSubmitted: (value) {
            _timer?.cancel();
            c.refine(search: value);
          },
        ),
      if (directory || c.section == WorkSection.events)
        ReportSelect(l.workFilter, c.filter, {
          'all': l.workAll,
          if (directory) ...{
            'active': l.active,
            'inactive': l.inactive,
            'earned': l.workEarned,
          },
          'outstanding': l.workOutstanding,
          'unconfirmed': l.workUnconfirmed,
        }, (v) => c.refine(filter: v)),
      if (directory || due || ranking)
        ReportSelect(l.workSort, c.sort, {
          if (directory) 'name': l.workerName,
          if (due) ...{
            'outstanding': l.workOutstanding,
            'oldest': l.workOldest,
          } else
            for (final m in metricNames(l).entries)
              if (ranking || !['average', 'cash'].contains(m.key))
                m.key: m.value,
        }, (v) => c.refine(sort: v)),
      if (ranking)
        ReportSelect(l.workLimit, c.top, {
          for (final n in [5, 10, 20]) n: l.workTop(n),
          0: l.workAll,
        }, (v) => c.refine(top: v)),
    ];
  }

  Widget _item(ReportItem item, double peak) {
    final writable = owner && !c.loading && !c.stale;
    return switch (item) {
      WorkerRow() when c.section == WorkSection.directory => WorkerEarningsRow(
        item,
        peak: peak,
        open: () => _profile(item.worker),
      ),
      WorkerRow() => WorkerMetricsCard(
        item,
        section: c.section,
        sort: c.sort,
        open: () => _profile(item.worker),
        unpaid: c.section == WorkSection.outstanding
            ? () => _profile(item.worker, unpaid: true)
            : null,
      ),
      WorkEvent() => AssignmentCard(
        item,
        recent: c.section == WorkSection.activity,
        open: () => _workspace(item.assignment.eventId),
        record: writable && item.assignment.canRecordPayment && !_opening
            ? () => _payment(item.assignment)
            : null,
      ),
      WorkPayment() => PaymentCard(item),
      EarningsBucket() => throw StateError('Use the trend chart'),
    };
  }

  Widget _filterButton(AppLocalizations l) => OutlinedButton.icon(
    onPressed: _showFilter,
    icon: const Icon(Icons.tune_rounded),
    label: Text(
      periodNames(l)[c.range.period]!,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final content = ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final summary = c.summary;
        final worker = summary?.worker;
        final result = c.result;
        final peak =
            result?.items
                .whereType<WorkerRow>()
                .map((row) => double.parse(row.metrics.earned))
                .fold<double>(0, (a, b) => a > b ? a : b) ??
            0.0;
        return RefreshIndicator(
          onRefresh: c.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.medium),
            children: [
              if (worker != null) WorkerIdentity(worker, registration: true),
              if (profile &&
                  summary != null &&
                  summary.earnings.isNotEmpty &&
                  c.section == WorkSection.overview)
                PeriodEarningsChart(summary.earnings),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (profile) _filterButton(l),
                  if (summary?.from != null)
                    Text(
                      l.workDates(
                        businessDate(summary!.from!),
                        businessDate(summary.to!),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
              if (c.loading || _opening) const LinearProgressIndicator(),
              if (c.error case final error?)
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          localizedAppErrorMessage(l, error),
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                        if (c.stale)
                          Text(
                            l.workStale,
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                        TextButton(onPressed: c.refresh, child: Text(l.retry)),
                      ],
                    ),
                  ),
                ),
              if (profile) _sections(l),
              if (summary != null &&
                  (!profile || c.section == WorkSection.overview)) ...[
                const SizedBox(height: 8),
                PayrollOverview(summary),
              ],
              const SizedBox(height: 12),
              if (!profile)
                Text(
                  c.section == WorkSection.directory
                      ? l.workByWorker
                      : _reports(l)[c.section]!,
                  style: theme.textTheme.titleMedium,
                ),
              if (c.search.isNotEmpty ||
                  c.filter.isNotEmpty &&
                      c.filter != 'all' &&
                      c.section != WorkSection.unconfirmed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text(c.search.isNotEmpty ? c.search : l.workFilter),
                    onDeleted: () {
                      _timer?.cancel();
                      _search.clear();
                      c.refine(
                        search: '',
                        filter: c.section == WorkSection.outstanding
                            ? ''
                            : 'all',
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
              if (result != null)
                if (result.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l.workEmpty, textAlign: TextAlign.center),
                  )
                else if (c.section == WorkSection.earnings)
                  EarningsChart(result)
                else
                  for (final item in result.items) _item(item, peak),
              if (c.loading && result != null) const LinearProgressIndicator(),
              if (c.more)
                OutlinedButton(
                  onPressed: c.loading || c.stale ? null : c.loadMore,
                  child: Text(l.loadMore),
                ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
    if (!profile) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(l.workers, style: theme.textTheme.headlineSmall),
                ),
                Flexible(
                  flex: 2,
                  child: ListenableBuilder(
                    listenable: c,
                    builder: (context, _) => _filterButton(l),
                  ),
                ),
                if (owner && regular)
                  IconButton.filledTonal(
                    tooltip: l.addWorker,
                    onPressed: () => _form(),
                    icon: const Icon(Icons.person_add_alt_1),
                  ),
              ],
            ),
          ),
          if (widget.workers.serving != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ReportSelect(
                l.servingCategory,
                category,
                {
                  WorkforceCategory.combined: l.servingCombined,
                  WorkforceCategory.regular: l.servingRegular,
                  WorkforceCategory.serving: l.servingStaff,
                },
                (next) {
                  if (next == category) return;
                  _timer?.cancel();
                  setState(() => category = next);
                  if (regular) c.refresh();
                },
              ),
            ),
          Expanded(
            child: regular
                ? content
                : ListenableBuilder(
                    listenable: c,
                    builder: (_, _) => ServingReports(
                      key: ValueKey(category),
                      service: widget.workers.serving!,
                      revision: c.revision,
                      // Dashboard defaults to elapsed periods. Request the same full
                      // calendar window as the regular and serving staff reports.
                      range:
                          category == WorkforceCategory.combined &&
                              c.summary?.from != null
                          ? (
                              period: WorkPeriod.custom,
                              from: c.summary!.from,
                              to: c.summary!.to,
                            )
                          : c.range,
                      combined: category == WorkforceCategory.combined,
                      openEvent: _workspace,
                    ),
                  ),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(l.workerProfile),
        actions: [
          if (owner)
            ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final worker = c.summary?.worker;
                return IconButton(
                  tooltip: l.editWorker,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: worker == null || c.loading || c.stale
                      ? null
                      : () => _form(worker),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.recovery case final recovery?)
              PaymentRecoveryNotice(recovery, onRefresh: c.refresh),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}
