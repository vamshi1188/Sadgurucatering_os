import 'dashboard_date_range.dart';

typedef Json = Map<String, dynamic>;

DashboardDateRange _range(Json json) =>
    (from: json['from'] as String, to: json['to'] as String);

/// Retain exact decimal strings until rendering. Ratios for plotting pixels
/// are computed independently of accounting amounts and labels.
class Money {
  Money(this.decimal) {
    if (!RegExp(r'^-?\d+(\.\d{1,2})?$').hasMatch(decimal)) {
      throw const FormatException('Invalid rupee value');
    }
  }
  final String decimal;
  bool get negative => decimal.startsWith('-');
  bool get zero => !RegExp('[1-9]').hasMatch(decimal);
  String get signed => negative || zero ? formatted : '+$formatted';
  String get formatted {
    final pieces = decimal.replaceFirst('-', '').split('.');
    final whole = pieces.first.replaceAllMapped(
      RegExp(r'(\d)(?=(?:\d{2})*\d{3}$)'),
      (m) => '${m[1]},',
    );
    final paise = pieces.length > 1 ? pieces[1].padRight(2, '0') : '00';
    return "${negative ? '−' : ''}₹$whole.$paise";
  }
}

enum Metric { income, expenses, profit }

Map<Metric, Money> _amounts(Json json) => {
  for (final metric in Metric.values)
    metric: Money(json[metric.name] as String),
};

class Totals {
  Totals.fromJson(Json json)
    : range = _range(json),
      amounts = _amounts(json),
      estimated = Money(json['estimated'] as String),
      margin = json['margin'] as String?,
      records = json['records'] as int;
  final DashboardDateRange range;
  final Map<Metric, Money> amounts;
  final Money estimated;
  final String? margin;
  final int records;
}

class Delta {
  Delta.fromJson(Json json)
    : amounts = _amounts(json),
      percentages = {
        for (final m in Metric.values) m: json['${m.name}_percent'] as String?,
      };
  final Map<Metric, Money> amounts;
  final Map<Metric, String?> percentages;
}

class TrendPoint {
  TrendPoint.fromJson(Json json)
    : date = json['date'] as String,
      amounts = _amounts(json),
      records = json['records'] as int;
  final String date;
  final Map<Metric, Money> amounts;
  final int records;
}

class Analytics {
  Analytics.fromJson(Json json)
    : current = Totals.fromJson(json['current']),
      previous = json['previous'] == null
          ? null
          : Totals.fromJson(json['previous']),
      change = json['change'] == null ? null : Delta.fromJson(json['change']),
      bucket = json['bucket'] as String,
      trend = [
        for (final item in json['trend'] as List) TrendPoint.fromJson(item),
      ];
  final Totals current;
  final Totals? previous;
  final Delta? change;
  final String bucket;
  final List<TrendPoint> trend;
}

class LabourSummary {
  LabourSummary.fromJson(Json json)
    : range = _range(json),
      events = json['events'] as int,
      active = json['active_workers'] as int,
      worked = json['unique_workers'] as int,
      regular = json['regular_assignments'] as int,
      serving = json['serving_assignments'] as int,
      unconfirmed = json['unconfirmed'] as int,
      regularWages = Money(json['regular_wages']),
      servingWages = Money(json['serving_wages']),
      cost = Money(json['labour_cost']),
      confirmed = Money(json['confirmed']),
      estimated = Money(json['estimated']),
      allocated = Money(json['allocated']),
      paid = Money(json['paid_in_period']),
      outstanding = Money(json['outstanding']),
      settled = json['settled_percent'] as String?;
  final DashboardDateRange range;
  final int events, active, worked, regular, serving, unconfirmed;
  final Money regularWages,
      servingWages,
      cost,
      confirmed,
      estimated,
      allocated,
      paid,
      outstanding;
  final String? settled;
}
