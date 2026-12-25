import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../localization/app_localizations.dart';
import '../widgets/finance_summary_cards.dart';

String ownerName(AppLocalizations l, String? code) => switch (code) {
  'me' => l.personalMe,
  'dad' => l.personalDad,
  _ => l.ownerCombined,
};
Map<String, String> paymentLabels(AppLocalizations l) => {
  'cash': l.methodCash,
  'upi': l.methodUPI,
  'bank_transfer': l.methodBank,
  'other': l.methodOther,
};

String rupees(String exact) => '₹ ${formatRupees(exact)}';

BigInt? paise(String input) {
  if (!RegExp(r'^\d{1,15}(\.\d{1,2})?$').hasMatch(input)) return null;
  final parts = input.split('.');
  return BigInt.parse(
    parts.first + (parts.length == 1 ? '00' : parts.last.padRight(2, '0')),
  );
}

String decimal(BigInt amount) {
  final s = amount.toString().padLeft(3, '0');
  return '${s.substring(0, s.length - 2)}.${s.substring(s.length - 2)}';
}

typedef Json = Map<String, dynamic>;

class OwnerEntry {
  OwnerEntry(this.raw);
  final Json raw;
  int get id => raw['claim_id'] as int;
  int? get expenseId => raw['expense_id'] as int?;
  int? get settlementId => raw['settlement_id'] as int?;
  String get payer => raw['payer'] as String;
  String get kind => raw['kind'] as String;
  String get date => raw['activity_date'] as String;
  String get remaining => raw['remaining'] as String;
  bool get paid => remaining == '0.00';
  String get amount =>
      (kind == 'claim' ? raw['spent'] : raw['received']) as String;
  String get title => raw['title'] as String;
  String source(AppLocalizations l) => expenseId != null
      ? raw['description'] as String
      : raw['worker_payment_id'] != null
      ? l.workWages
      : l.servingStaff;
  String type(AppLocalizations l) => switch (kind) {
    'reversal' => l.ownerReversal,
    'payment' => l.ownerPaid,
    _ => l.ownerClaim,
  };
}

BigInt balance(Iterable<OwnerEntry> claims) =>
    claims.fold(BigInt.zero, (sum, c) => sum + paise(c.remaining)!);

/// Keep selection explicit and allocate an exact amount oldest first.
List<Json> allocate(Iterable<OwnerEntry> claims, BigInt amount) {
  final sorted = claims.toList()
    ..sort(
      (a, b) =>
          a.date == b.date ? a.id.compareTo(b.id) : a.date.compareTo(b.date),
    );
  if (amount <= BigInt.zero || amount > balance(sorted)) {
    throw ArgumentError.value(amount);
  }
  final result = <Json>[];
  for (final row in sorted) {
    if (amount == BigInt.zero) break;
    final due = paise(row.remaining)!;
    final applied = amount < due ? amount : due;
    if (applied > BigInt.zero) {
      result.add({'claim_id': row.id, 'amount': decimal(applied)});
    }
    amount -= applied;
  }
  return result;
}

class OwnerStatement {
  const OwnerStatement(this.summary, this.rows, this.total);
  final Json summary;
  final List<OwnerEntry> rows;
  final int total;
  bool get more => rows.length < total;
  factory OwnerStatement.parse(dynamic data) {
    final page = data['page'] as Json;
    return OwnerStatement(
      data['summary'] as Json,
      (page['rows'] as List).map((r) => OwnerEntry(r as Json)).toList(),
      page['total'] as int,
    );
  }
  static Future<OwnerStatement> fetch(
    ApiClient api,
    Json query, {
    OwnerStatement? previous,
    bool complete = false,
  }) async {
    var current = previous;
    final rows = <OwnerEntry>[...?previous?.rows];
    do {
      final next = (await api.get<OwnerStatement>(
        '/owners/statement',
        queryParameters: {...query, 'offset': rows.length},
        parser: OwnerStatement.parse,
      )).data;
      if (current != null &&
          (next.total != current.total ||
              next.summary['revision'] != current.summary['revision'] ||
              next.rows.isEmpty)) {
        throw const ApiException(message: 'Statement changed', statusCode: 409);
      }
      rows.addAll(next.rows);
      current = OwnerStatement(next.summary, rows, next.total);
    } while (complete && current.more);
    return current;
  }
}
