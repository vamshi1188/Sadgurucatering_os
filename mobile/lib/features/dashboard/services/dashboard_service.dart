import '../../../core/network/api_client.dart';
import '../models/analytics.dart';
import '../models/dashboard_date_range.dart';
import '../models/dashboard_period.dart';
import '../models/schedule.dart';

class DashboardService {
  const DashboardService(this._apiClient);
  final ApiClient _apiClient;
  static const pageSize = 25;

  Future<T> _read<T>(
    String endpoint,
    T Function(Json) factory,
    Map<String, dynamic> query,
  ) async => (await _apiClient.get<T>(
    '/dashboard/$endpoint',
    queryParameters: query,
    parser: (body) => factory(body as Json),
  )).data;

  Future<Analytics> analytics(
    ReportFilter filter,
    Basis basis, {
    Comparison? comparison,
  }) => _read('analytics', Analytics.fromJson, {
    ...filter.query,
    'basis': basis.name,
    if (comparison != null) 'compare': comparison.name,
  });

  Future<LabourSummary> workforce(ReportFilter filter) =>
      _read('workforce', LabourSummary.fromJson, filter.query);

  Future<Upcoming> upcoming() => _read('upcoming', Upcoming.fromJson, {});

  Future<Schedule> calendar(
    ScheduleQuery query,
  ) => _read('calendar', Schedule.fromJson, {
    if (query.range case final range?) ...{'from': range.from, 'to': range.to},
    if (query.status != null) 'status': query.status,
    if (query.staff != null) 'staff': query.staff,
    if (query.future) 'future': true,
    if (query.search.isNotEmpty) 'q': query.search,
    'offset': query.offset,
    'limit': pageSize,
  });
}
