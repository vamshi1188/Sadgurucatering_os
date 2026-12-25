import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_error_localization.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import 'ledger.dart';
import 'payment_fields.dart';

class SettlementScreen extends StatefulWidget {
  const SettlementScreen({
    required this.api,
    required this.payer,
    required this.query,
    this.reverse,
    super.key,
  });
  final ApiClient api;
  final String payer;
  final Json query;
  final OwnerEntry? reverse;
  @override
  State<SettlementScreen> createState() => _SettlementScreenState();
}

class _SettlementScreenState extends State<SettlementScreen> {
  final _reference = TextEditingController();
  final _amount = TextEditingController();
  final _form = GlobalKey<FormState>();
  final _request = const Uuid().v4();
  final _ids = <int>{};
  List<OwnerEntry>? _rows;
  List<OwnerEntry> get _selected =>
      _rows?.where((r) => _ids.contains(r.id)).toList() ?? [];
  bool _busy = false;
  ApiException? _error;
  String _method = 'cash';
  DateTime _date = indiaToday();
  @override
  void initState() {
    super.initState();
    if (widget.reverse == null) _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await OwnerStatement.fetch(widget.api, {
        ...widget.query,
        'payer': widget.payer,
        'mode': 'pending',
      }, complete: true);
      if (!mounted) return;
      _rows = data.rows.reversed.toList();
      _selectAll();
    } on ApiException catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _selectAll() {
    _ids
      ..clear()
      ..addAll(_rows!.take(1000).map((r) => r.id));
    _amount.text = decimal(balance(_selected));
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context)!;
    if (_busy || !_form.currentState!.validate()) return;
    final reversal = widget.reverse;
    final details = reversal == null
        ? '${ownerName(l, widget.payer)} · ${rupees(_amount.text)} · ${paymentLabels(l)[_method]}\n${dayKey(_date)}\n${l.ownerNoTransfer}'
        : '#${reversal.settlementId} · ${ownerName(l, widget.payer)} · ${rupees(reversal.raw["settlement_total"] ?? reversal.amount)}\n${l.ownerReverseHint}';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(reversal == null ? l.workConfirmPayment : l.ownerReverse),
        content: Text(details),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.post<Json>(
        reversal == null ? '/owners/settlements' : '/owners/reversals',
        sessionGuard: () => mounted,
        data: {
          'request_id': _request,
          'payment_date': dayKey(_date),
          if (reversal == null) ...{
            'payer': widget.payer,
            'payment_method': _method,
            'payment_reference': _reference.text.trim(),
            'allocations': allocate(_selected, paise(_amount.text.trim())!),
          } else ...{
            'settlement_id': reversal.settlementId,
            'reason': _reference.text.trim(),
          },
        },
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(l, e))));
      }
    }
  }

  String _message(AppLocalizations l, ApiException e) => e.statusCode == 409
      ? l.ownerConflict
      : localizedAppErrorMessage(l, ErrorHandler.fromApiException(e));
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final reversal = widget.reverse;
    final rows = _rows;
    final selected = _selected;
    final maximum = balance(selected);
    return Scaffold(
      appBar: AppBar(
        title: Text(reversal == null ? l.ownerRecord : l.ownerReverse),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                ownerName(l, widget.payer),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error case final e?) ...[
                Text(_message(l, e)),
                if (rows == null && reversal == null)
                  TextButton(onPressed: _load, child: Text(l.retry)),
              ],
              if (reversal != null) ...[
                Text('#${reversal.settlementId} · ${reversal.date}'),
                Text(
                  '${l.ownerFullAmount} · ${rupees(reversal.raw["settlement_total"] ?? reversal.amount)}',
                ),
                Text(l.ownerReverseHint),
                Text('${l.workDate} · ${dayKey(_date)}'),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _reference,
                  maxLength: 255,
                  enabled: !_busy,
                  decoration: InputDecoration(labelText: l.ownerReason),
                  validator: (s) =>
                      (s ?? '').trim().isEmpty ? l.workerRequired : null,
                ),
              ] else if (rows != null && rows.isNotEmpty) ...[
                Text(l.ownerNoTransfer),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amount,
                  enabled: !_busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: l.workPaymentAmount),
                  validator: (s) {
                    final value = paise((s ?? '').trim());
                    if (value == null || value <= BigInt.zero) {
                      return l.invalidAmount;
                    }
                    if (value > maximum) {
                      return l.workLimitAmount(rupees(decimal(maximum)));
                    }
                    return null;
                  },
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _amount.text = decimal(maximum),
                  child: Text('${l.workFull} · ${rupees(decimal(maximum))}'),
                ),
                PaymentFields(
                  date: _date,
                  onDate: (v) => setState(() => _date = v),
                  method: _method,
                  onMethod: (v) => setState(() => _method = v),
                  reference: _reference,
                  enabled: !_busy,
                ),
              ] else if (rows != null)
                Text(l.workEmpty),
              if (reversal != null || (rows?.isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: FilledButton(
                    onPressed: _busy || reversal == null && selected.isEmpty
                        ? null
                        : _save,
                    child: Text(
                      reversal == null ? l.ownerRecord : l.ownerReverse,
                    ),
                  ),
                ),
              if (rows != null && rows.isNotEmpty) ...[
                Text(l.ownerCarry),
                if (rows.length > 1000) Text(l.ownerPageLimit),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => setState(_selectAll),
                      child: Text(l.ownerAll),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _ids.clear();
                              _amount.clear();
                            }),
                      child: Text(l.ownerClear),
                    ),
                  ],
                ),
                for (final r in rows)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${r.title} · ${r.source(l)}'),
                    subtitle: Text('${r.date} · ${rupees(r.remaining)}'),
                    value: _ids.contains(r.id),
                    onChanged:
                        _busy || _ids.length >= 1000 && !_ids.contains(r.id)
                        ? null
                        : (yes) => setState(() {
                            if (yes == true) {
                              _ids.add(r.id);
                            } else {
                              _ids.remove(r.id);
                            }
                            _amount.text = decimal(balance(_selected));
                          }),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
