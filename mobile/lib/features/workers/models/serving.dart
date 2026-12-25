import 'workforce_report.dart';

int wagePaise(String value) {
  final parts = value.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

String fromPaise(int value) =>
    '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';

String? servingTotal(String headcount, String rate) {
  final people = int.tryParse(headcount, radix: 10);
  if (people == null ||
      people < 1 ||
      people > 100000 ||
      !RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(rate)) {
    return null;
  }
  final amount = wagePaise(rate) * people;
  return amount <= 0 || amount > 999999999999 ? null : fromPaise(amount);
}

class ServingGroup {
  ServingGroup.fromJson(Json j)
    : id = j['id'],
      eventId = j['event_id'],
      version = j['version'],
      headcount = j['headcount'],
      rate = j['wage_per_person'],
      cost = j['wage_cost'],
      confirmed = j['confirmed'],
      paid = j['paid_amount'],
      pending = j['pending_amount'] {
    final decimal = RegExp(r'^\d{1,10}(\.\d{2})$');
    if (!decimal.hasMatch(paid) ||
        (pending != null && !decimal.hasMatch(pending!)) ||
        id <= 0 ||
        eventId <= 0 ||
        version <= 0 ||
        servingTotal(headcount.toString(), rate) != cost ||
        confirmed != (pending != null) ||
        (!confirmed && paid != '0.00') ||
        (confirmed &&
            wagePaise(paid) + wagePaise(pending!) != wagePaise(cost))) {
      throw const FormatException('Invalid serving group');
    }
  }
  final int id, eventId, version, headcount;
  final String rate, cost, paid;
  final String? pending;
  final bool confirmed;
  bool get payable => confirmed && pending != '0.00';
}

// Validate each amount and date before replacing the last usable report.
void validateServingReport(Json report) {
  final money = RegExp(r'^\d+\.\d{2}$');
  for (final name in [
    'confirmed',
    'estimated',
    'outstanding',
    'allocated',
    'paid_in_period',
    if (report['average'] != null) 'average',
  ]) {
    if (report[name] is! String || !money.hasMatch(report[name])) {
      throw const FormatException('Invalid wage amount');
    }
  }
  for (final name in ['events', 'assignments', 'unconfirmed']) {
    if (report[name] is! int || report[name] < 0) {
      throw const FormatException('Invalid serving count');
    }
  }
  if (report['events'] > 0 &&
      !['day', 'month', 'year'].contains(report['interval'])) {
    throw const FormatException('Invalid trend period');
  }
  for (final point in report['trend']) {
    if ((point['start'] as String).length != 10 ||
        DateTime.tryParse(point['start']) == null ||
        !money.hasMatch(point['confirmed']) ||
        !money.hasMatch(point['estimated'])) {
      throw const FormatException('Invalid trend data');
    }
  }
}
