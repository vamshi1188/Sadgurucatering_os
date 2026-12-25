import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../localization/app_localizations.dart';
import 'ledger.dart';

Map<String, String> summaryLabels(AppLocalizations l) => {
  'opening': l.ownerOpening,
  'spent': l.ownerSpent,
  'received': l.ownerReceived,
  'closing': l.ownerClosing,
  'current': l.ownerCurrent,
};

List<List<String>> statementTable(
  AppLocalizations l,
  OwnerStatement data,
  String payer,
  String range,
) {
  if (data.more) throw StateError('Incomplete statement');
  return [
    [l.ownerSettlements, payer, range, 'INR'],
    for (final e in summaryLabels(l).entries)
      [e.value, data.summary[e.key] as String],
    [
      l.ownerActivity,
      l.workDate,
      l.paymentPayer,
      l.events,
      l.description,
      l.ownerSpent,
      l.ownerReceived,
      l.ownerClaim,
      l.ownerPaid,
      l.workMethod,
      l.ownerReference,
      l.workRecorder,
      l.workRecorded,
      l.ownerClassifiedBy,
    ],
    for (final r in data.rows)
      [
        r.type(l),
        r.date,
        ownerName(l, r.payer),
        '#${r.raw["event_id"]} ${r.title}',
        r.source(l),
        r.raw['spent'] as String,
        r.raw['received'] as String,
        '${r.id}',
        '${r.settlementId ?? ""}',
        paymentLabels(l)[r.raw['payment_method']] ?? '',
        r.raw['payment_reference'] as String,
        '${r.raw["recorded_by"] ?? ""}',
        '${r.raw["created_at"] ?? ""}',
        '${r.raw["classified_by"] ?? ""}',
      ],
  ];
}

String statementCsv(List<List<String>> rows) {
  String field(String value) {
    // Quoting alone does not prevent spreadsheet formulas in event titles or references.
    final formula =
        RegExp(r'^[\s\uFEFF]*[=+@-]').hasMatch(value) &&
        !RegExp(r'^-?\d+\.\d{2}$').hasMatch(value);
    final safe = value.replaceAll('"', '""');
    return '"${formula ? "'" : ""}$safe"';
  }

  return '\uFEFF${rows.map((row) => row.map(field).join(',')).join('\r\n')}\r\n';
}

Future<void> shareStatement(List<List<String>> rows, bool pdf) async {
  final name = 'owner-statement.${pdf ? "pdf" : "csv"}';
  final bytes = pdf
      ? await const MethodChannel('sadguru/owner_statements')
            .invokeMethod<Uint8List>('render', rows)
      : Uint8List.fromList(utf8.encode(statementCsv(rows)));
  if (bytes == null || bytes.isEmpty) throw StateError('Empty statement');
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(bytes, mimeType: pdf ? 'application/pdf' : 'text/csv'),
      ],
      fileNameOverrides: [name],
    ),
  );
}
