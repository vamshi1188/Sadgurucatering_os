import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/workforce_report.dart';

abstract interface class WorkforceReports {
  Future<WorkforceSummary> summary(WorkRange range, int? workerId);
  Future<ReportPage> list(WorkQuery query, int page);
}

class WorkforceService implements WorkforceReports {
  const WorkforceService(this.client);
  final ApiClient client;

  Future<T> _read<T>(
    String endpoint,
    WorkRange range,
    int? id,
    Json options,
    T Function(Json) parse,
  ) async {
    final path = id == null ? '/workers' : '/workers/$id';
    try {
      final response = await client.get<T>(
        '$path/$endpoint',
        queryParameters: {
          'period': range.period.key,
          if (range.period == WorkPeriod.custom) ...{
            'from': range.from,
            'to': range.to,
          },
          ...options,
        },
        parser: (data) {
          if (data is! Json ||
              data['period'] != range.period.key ||
              (range.period == WorkPeriod.custom &&
                  (data['from'] != range.from || data['to'] != range.to))) {
            throw const FormatException('Invalid period');
          }
          return parse(data);
        },
      );
      return response.data;
    } on FormatException {
      throw const ApiException(message: 'Invalid server response');
    }
  }

  @override
  Future<WorkforceSummary> summary(WorkRange range, int? workerId) =>
      _read('summary', range, workerId, {}, (j) {
        final result = WorkforceSummary.fromJson(j);
        if (result.worker?.id != workerId) {
          throw const FormatException('Incorrect worker');
        }
        return result;
      });

  @override
  Future<ReportPage> list(WorkQuery query, int page) {
    final (path, parse) = switch (query.section) {
      WorkSection.directory => ('directory', WorkerRow.fromJson),
      WorkSection.outstanding => ('outstanding', WorkerRow.fromJson),
      WorkSection.rankings => ('rankings', WorkerRow.fromJson),
      WorkSection.activity ||
      WorkSection.unconfirmed ||
      WorkSection.events => ('events', WorkEvent.fromJson),
      WorkSection.payments => ('payments', WorkPayment.fromJson),
      WorkSection.earnings => ('earnings', EarningsBucket.fromJson),
      WorkSection.overview => throw StateError('Overview has no list'),
    };
    final trend = path == 'earnings';
    return _read(
      path,
      query.range,
      query.workerId,
      {
        if (!trend) ...{'page': page, 'page_size': query.size},
        if (query.search.trim().isNotEmpty) 'search': query.search.trim(),
        if (query.sort.isNotEmpty) 'sort': query.sort,
        if (query.filter.isNotEmpty) 'filter': query.filter,
      },
      (j) {
        final result = ReportPage.fromJson(j, parse, trend: trend);
        if (result.page != page ||
            query.section == WorkSection.rankings &&
                result.items.cast<WorkerRow>().any(
                  (item) => item.rank == null,
                )) {
          throw const FormatException('Invalid report page');
        }
        return result;
      },
    );
  }
}
