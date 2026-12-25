import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../localization/app_localizations.dart';
import '../../dashboard/models/analytics.dart' show LabourSummary;
import '../../dashboard/models/dashboard_period.dart';
import '../../dashboard/services/dashboard_service.dart';
import '../models/serving.dart';
import '../models/worker.dart';
import '../models/workforce_report.dart';
import '../services/serving_service.dart';
import 'workforce_display.dart';

enum WorkforceCategory { combined, regular, serving }

class ServingReports extends StatefulWidget {
  const ServingReports({
    super.key,
    required this.service,
    this.range,
    this.groupId,
    this.combined = false,
    this.openEvent,
    this.revision = 0,
  });
  final ServingService service;
  final int revision;
  final WorkRange? range;
  final int? groupId;
  final bool combined;
  final Future<void> Function(int)? openEvent;
  @override
  State<ServingReports> createState() => _ServingReportsState();
}

class _ServingReportsState extends State<ServingReports> {
  int _version = 0;
  bool _loading = false, _failed = false;
  late bool _payments = widget.groupId != null;
  String _sort = 'date';
  Json? _page;
  LabourSummary? _combined;
  final _count = NumberFormat.decimalPattern('en_IN');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ServingReports oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.range != oldWidget.range ||
        widget.combined != oldWidget.combined ||
        oldWidget.groupId != widget.groupId) {
      _load(reset: true);
    } else if (widget.revision != oldWidget.revision) {
      _load();
    }
  }

  Future<void> _load({bool reset = false, int page = 1}) async {
    final version = ++_version;
    setState(() {
      _loading = true;
      _failed = false;
      if (reset) {
        _page = null;
        _combined = null;
      }
    });
    try {
      if (widget.combined) {
        final range = widget.range!;
        final result = await DashboardService(widget.service.client).workforce((
          period: FinancialPeriod.values.byName(range.period.name),
          custom: range.from == null
              ? null
              : (from: range.from!, to: range.to!),
        ));
        if (!mounted || version != _version) return;
        _combined = result;
      } else {
        final result = await widget.service.report(
          endpoint: widget.groupId != null
              ? '/serving/${widget.groupId}/payments'
              : _payments
              ? '/serving/payments'
              : '/serving/report',
          range: widget.range,
          page: page,
          sort: _payments ? null : _sort,
        );
        if (!mounted || version != _version) return;
        if (page > 1) {
          result['items'] = [..._page!['items'], ...result['items']];
        }
        _page = result;
      }
    } catch (_) {
      if (mounted && version == _version) _failed = true;
    } finally {
      if (mounted && version == _version) setState(() => _loading = false);
    }
  }

  Future<void> _open(int event) async {
    await widget.openEvent!(event);
    if (mounted) await _load();
  }

  Widget _summary(AppLocalizations l, LabourSummary report) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.range?.period != WorkPeriod.allTime)
        Text(
          l.workDates(
            businessDate(report.range.from),
            businessDate(report.range.to),
          ),
        ),
      DetailLine(l.assignedEvents, _count.format(report.events)),
      DetailLine(l.dashActive, _count.format(report.active)),
      DetailLine(l.workConfirmed, _count.format(report.worked)),
      DetailLine(l.dashRegular, _count.format(report.regular)),
      DetailLine(l.dashServing, _count.format(report.serving)),
      const Divider(),
      DetailLine(l.dashRegularWages, report.regularWages.formatted),
      DetailLine(l.dashServingWages, report.servingWages.formatted),
      DetailLine(l.dashCost, report.cost.formatted),
      DetailLine(l.workOpen, _count.format(report.unconfirmed)),
      DetailLine(l.dashEstimated, report.estimated.formatted),
      DetailLine(l.dashConfirmed, report.confirmed.formatted),
      DetailLine(l.servingAllocated, report.allocated.formatted),
      DetailLine(l.servingOutstanding, report.outstanding.formatted),
      DetailLine(l.workCash, report.paid.formatted),
      if (report.settled != null)
        DetailLine(l.dashSettled, '${report.settled}%'),
      Text(l.workScope),
    ],
  );

  Widget _event(AppLocalizations l, Json row, int index) {
    final g = ServingGroup.fromJson(row);
    return Card(
      child: InkWell(
        onTap: () => _open(g.eventId),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _sort == 'date'
                    ? row['event_title']
                    : l.workRank(index + 1, row['event_title']),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${businessDate(row['event_date'])} · ${_count.format(g.headcount)} × ${inr(g.rate)}',
              ),
              DetailLine(
                g.confirmed ? l.dashConfirmed : l.dashEstimated,
                inr(g.cost),
              ),
              DetailLine(l.servingAllocated, inr(g.paid)),
              DetailLine(
                l.servingOutstanding,
                g.confirmed ? inr(g.pending!) : '—',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _payment(AppLocalizations l, Json row) {
    final p = WorkerPayment.fromJson(row);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.openEvent != null)
              TextButton(
                onPressed: () => _open(row['event_id']),
                child: Text(row['event_title']),
              ),
            Text(inr(p.amount), style: Theme.of(context).textTheme.titleLarge),
            DetailLine(l.workDate, businessDate(p.paymentDate)),
            DetailLine(l.workMethod, methodName(l, p.paymentMethod)),
            if (p.payer case final payer?)
              DetailLine(l.paymentPayer, fundingLabel(l, payer)),
            if (p.paymentReference case final ref?)
              DetailLine(l.workReference, ref),
            DetailLine(l.workRecorder, '#${p.recordedBy}'),
            DetailLine(l.workRecorded, businessTime(p.createdAt)),
            DetailLine(l.workTransaction, '#${p.id}'),
            SelectableText(p.requestId),
          ],
        ),
      ),
    );
  }

  Widget _trend(AppLocalizations l, List rows, String interval) {
    int total(Json row) =>
        wagePaise(row['confirmed']) + wagePaise(row['estimated']);
    final peak = rows.fold<int>(0, (a, b) => total(b) > a ? total(b) : a);
    final length = switch (interval) {
      'month' => 7,
      'year' => 4,
      _ => 10,
    };
    return ExpansionTile(
      title: Text(l.servingTrend),
      children: [
        for (final point in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                DetailLine(
                  (point['start'] as String).substring(0, length),
                  inr(fromPaise(total(point))),
                ),
                LinearProgressIndicator(
                  value: peak == 0 ? 0 : total(point) / peak,
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _history(AppLocalizations l, Json page) {
    final items = page['items'] as List;
    final pagination = page['pagination'];
    return [
      if (page['from'] != null)
        Text(l.workDates(businessDate(page['from']), businessDate(page['to']))),
      if (!_payments) ...[
        DetailLine(l.totalEvents, _count.format(page['events'])),
        DetailLine(l.dashServing, _count.format(page['assignments'])),
        DetailLine(l.workOpen, _count.format(page['unconfirmed'])),
        DetailLine(l.dashConfirmed, inr(page['confirmed'])),
        DetailLine(l.dashEstimated, inr(page['estimated'])),
        DetailLine(l.servingAllocated, inr(page['allocated'])),
        DetailLine(l.servingOutstanding, inr(page['outstanding'])),
        DetailLine(l.workCash, inr(page['paid_in_period'])),
        DetailLine(
          l.servingAverage,
          page['average'] == null ? '—' : inr(page['average']),
        ),
        Text(l.servingScope, style: Theme.of(context).textTheme.bodySmall),
        if (items.isNotEmpty) _trend(l, page['trend'], page['interval']),
        const SizedBox(height: 14),
        ReportSelect(
          l.servingRank,
          _sort,
          {
            'date': l.eventDate,
            'headcount': l.servingCount,
            'wages': l.servingExpense,
            'outstanding': l.servingOutstanding,
            'rate': l.servingRate,
          },
          (sort) {
            _sort = sort;
            _load(reset: true);
          },
        ),
      ],
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_payments ? l.workNoPayments : l.workEmpty),
        ),
      for (final (index, row) in items.indexed)
        _payments ? _payment(l, row) : _event(l, row, index),
      if (pagination['page'] < pagination['total_pages'])
        OutlinedButton(
          onPressed: _loading || _failed
              ? null
              : () => _load(page: pagination['page'] + 1),
          child: Text(l.loadMore),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (!widget.combined && widget.groupId == null)
            Wrap(
              spacing: 6,
              children: [
                for (final payments in [false, true])
                  ChoiceChip(
                    label: Text(
                      payments ? l.workPaymentHistory : l.workHistory,
                    ),
                    selected: _payments == payments,
                    onSelected: (_) {
                      _payments = payments;
                      _load(reset: true);
                    },
                  ),
              ],
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_failed) ...[
            Text(
              _combined != null || _page != null ? l.workStale : l.unknownError,
            ),
            TextButton(onPressed: _load, child: Text(l.retry)),
          ],
          if (_combined case final report?) _summary(l, report),
          if (_page case final page?) ..._history(l, page),
        ],
      ),
    );
  }
}
