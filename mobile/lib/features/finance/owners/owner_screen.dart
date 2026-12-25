import 'package:flutter/material.dart';

import '../../../core/errors/app_error_localization.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import 'ledger.dart';
import 'settlement_screen.dart';
import 'statement_export.dart';

class OwnerScreen extends StatefulWidget {
  const OwnerScreen({required this.api, super.key});
  final ApiClient api;
  @override
  State<OwnerScreen> createState() => _OwnerScreenState();
}

class _OwnerScreenState extends State<OwnerScreen> {
  String _payer = '', _period = 'month', _mode = '';
  DateTimeRange? _custom;
  OwnerStatement? _data;
  bool _loading = false, _exporting = false;
  int _sequence = 0;
  int _pickerGeneration = 0;
  ApiException? _error;
  late Json _query;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Json _filters() {
    final now = indiaToday();
    final from = switch (_period) {
      'today' => now,
      'week' => now.subtract(Duration(days: now.weekday - 1)),
      'month' => DateTime.utc(now.year, now.month),
      'last' => DateTime.utc(now.year, now.month - 1),
      'year' => DateTime.utc(now.year),
      'fy' => DateTime.utc(now.year - (now.month < 4 ? 1 : 0), 4),
      'custom' => _custom!.start,
      _ => null,
    };
    final to = switch (_period) {
      'last' => DateTime.utc(now.year, now.month, 0),
      'custom' => _custom!.end,
      _ => now,
    };
    return {
      if (from != null) ...{'from': dayKey(from), 'to': dayKey(to)},
      if (_payer != '') 'payer': _payer,
      if (_mode != '') 'mode': _mode,
    };
  }

  Future<void> _refresh({bool more = false, bool reset = false}) async {
    final seq = ++_sequence;
    setState(() {
      _error = null;
      if (reset) _data = null;
      _loading = true;
      if (!more) _query = _filters();
    });
    try {
      final data = await OwnerStatement.fetch(
        widget.api,
        _query,
        previous: more ? _data : null,
      );
      if (mounted && seq == _sequence) setState(() => _data = data);
    } on ApiException catch (e) {
      if (mounted && seq == _sequence) setState(() => _error = e);
    } finally {
      if (mounted && seq == _sequence) setState(() => _loading = false);
    }
  }

  Future<void> _select(String? period) async {
    if (period == null) return;
    if (period == 'custom') {
      final value = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: indiaToday(),
        initialDateRange: _custom,
      );
      if (value == null || !mounted) {
        if (mounted) setState(() => _pickerGeneration++);
        return;
      }
      _custom = value;
    }
    _period = period;
    await _refresh(reset: true);
  }

  String _range(AppLocalizations l) => _query.containsKey('from')
      ? '${_query["from"]} – ${_query["to"]}'
      : l.allTime;

  Future<void> _export(bool pdf) async {
    final l = AppLocalizations.of(context)!;
    final seq = _sequence;
    final query = Json.of(_query)..remove('mode');
    setState(() => _exporting = true);
    try {
      final data = await OwnerStatement.fetch(
        widget.api,
        query,
        complete: true,
      );
      if (!mounted || seq != _sequence) return;
      await shareStatement(
        statementTable(l, data, ownerName(l, _payer), _range(l)),
        pdf,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.unknownError)));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _open({OwnerEntry? reverse}) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SettlementScreen(
          api: widget.api,
          payer: reverse?.payer ?? _payer,
          query: Json.of(_query),
          reverse: reverse,
        ),
      ),
    );
    if (mounted && result == true) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final data = _data;
    final ready = data != null && _error == null && !_loading;
    final modes = {
      '': l.ownerActivity,
      'events': l.eventFinancialBreakdown,
      'history': l.ownerHistory,
      'pending': l.ownerPending,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(l.ownerSettlements),
        actions: [
          PopupMenuButton<bool>(
            tooltip: l.ownerExport,
            enabled: ready && !_exporting,
            onSelected: _export,
            itemBuilder: (_) => [
              for (final pdf in [false, true])
                PopupMenuItem(
                  value: pdf,
                  child: Text('${l.ownerExport} · ${pdf ? "PDF" : "CSV"}'),
                ),
            ],
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final payer in ['', 'me', 'dad'])
                    ChoiceChip(
                      selected: _payer == payer,
                      label: Text(ownerName(l, payer)),
                      onSelected: (_) {
                        _payer = payer;
                        _refresh(reset: true);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _period,
                key: ValueKey((_period, _custom, _pickerGeneration)),
                isExpanded: true,
                decoration: InputDecoration(labelText: l.workPeriod),
                items: [
                  for (final e in {
                    'today': l.today,
                    'week': l.thisWeek,
                    'month': l.thisMonth,
                    'last': l.lastMonth,
                    'year': l.thisYear,
                    'fy': l.ownerFY,
                    'all': l.allTime,
                    'custom': l.customRange,
                  }.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: _select,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_range(l)),
              ),
              if (_loading || _exporting) const LinearProgressIndicator(),
              if (_error case final error?) ...[
                Text(
                  error.statusCode == 409
                      ? l.ownerConflict
                      : localizedAppErrorMessage(
                          l,
                          ErrorHandler.fromApiException(error),
                        ),
                ),
                if (data != null) Text(l.workStale),
                OutlinedButton(onPressed: _refresh, child: Text(l.retry)),
              ],
              if (data != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final e in summaryLabels(l).entries) ...[
                          if (e.key == 'current') const Divider(),
                          _line(
                            e.value,
                            data.summary[e.key],
                            bold: e.key == 'current',
                          ),
                        ],
                        if (_payer == '')
                          for (final p in data.summary['people'])
                            _line(ownerName(l, p['payer']), p['current']),
                      ],
                    ),
                  ),
                ),
                if (_payer != '')
                  FilledButton.icon(
                    onPressed: ready && data.summary['current'] != '0.00'
                        ? () => _open()
                        : null,
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(l.ownerRecord),
                  )
                else
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final p in data.summary['people'])
                        if (p['current'] != '0.00')
                          OutlinedButton(
                            onPressed: ready
                                ? () {
                                    _payer = p['payer'];
                                    _refresh(reset: true);
                                  }
                                : null,
                            child: Text(
                              '${l.ownerRecord} · ${ownerName(l, p["payer"])}',
                            ),
                          ),
                    ],
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in modes.entries)
                      ChoiceChip(
                        selected: _mode == m.key,
                        label: Text(m.value),
                        onSelected: (_) {
                          _mode = m.key;
                          _refresh(reset: true);
                        },
                      ),
                  ],
                ),
                if (_mode == 'pending') Text(l.ownerCarry),
                if (data.rows.isEmpty) Text(l.workEmpty),
                for (final row in data.rows)
                  if (_mode == 'events')
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('${row.title} · ${row.raw["event_date"]}'),
                            _line(l.ownerSpent, row.raw['spent']),
                            _line(l.ownerReceived, row.raw['received']),
                          ],
                        ),
                      ),
                    )
                  else
                    _entry(l, row, ready),
                if (data.more)
                  OutlinedButton(
                    onPressed: ready ? () => _refresh(more: true) : null,
                    child: Text(l.loadMore),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(String label, String amount, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      children: [
        Text(label),
        Text(
          rupees(amount),
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
  Widget _entry(AppLocalizations l, OwnerEntry row, bool ready) {
    final r = row.raw;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _line(
              '${row.type(l)} · ${ownerName(l, row.payer)}',
              row.amount,
              bold: true,
            ),
            Text('${row.date} · ${row.title} · ${row.source(l)}'),
            if (r['inferred_date'] == true && row.kind == 'claim')
              Text(l.ownerDateEstimate),
            if (row.kind == 'claim') _line(l.ownerBalance, row.remaining),
            if (row.kind == 'payment' &&
                r['settlement_total'] != null &&
                r['settlement_total'] != row.amount)
              _line(l.ownerFullAmount, r['settlement_total']),
            Text(
              [
                '${l.ownerClaim} #${row.id}',
                if (row.settlementId != null)
                  '${l.ownerPaid} #${row.settlementId}',
                if (r['payment_method'] != '')
                  paymentLabels(l)[r['payment_method']]!,
                if (r['payment_reference'] != '') r['payment_reference'],
                if (r['recorded_by'] != null)
                  '${l.workRecorder} #${r["recorded_by"]}',
                if (r['classified_by'] != null && r['recorded_by'] == null)
                  '${l.ownerClassifiedBy} #${r["classified_by"]}',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (row.kind == 'payment')
              if (r['reversed'] == true)
                Text(l.ownerReversed)
              else
                TextButton(
                  onPressed: ready ? () => _open(reverse: row) : null,
                  child: Text(l.ownerReverse),
                ),
          ],
        ),
      ),
    );
  }
}
