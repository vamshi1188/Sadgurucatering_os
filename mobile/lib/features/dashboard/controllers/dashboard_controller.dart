import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/analytics.dart';
import '../models/dashboard_date_range.dart';
import '../models/dashboard_period.dart';
import '../models/schedule.dart';
import '../services/dashboard_date_range_service.dart';
import '../services/dashboard_service.dart';

/// A section only retains data while refreshing the *same* filter. A request
/// started before a mutation cannot overwrite the forced read that follows it.
class DashboardSection<T> extends ChangeNotifier {
  int _generation = 0;
  bool _disposed = false;
  Future<void>? _pending;
  Object? _key;
  T? data;
  AppError? error;
  bool get loading => _pending != null;
  bool get stale => data != null && (loading || error != null);

  Future<void> read(
    Object key,
    Future<T> Function() fetch, {
    bool force = false,
  }) {
    if (_disposed) return Future.value();
    if (!force && _pending != null && key == _key) return _pending!;
    if (key != _key) data = null;
    _key = key;
    error = null;
    final generation = ++_generation;
    final result = Future.sync(fetch)
        .then<void>(
          (value) {
            if (generation == _generation) data = value;
          },
          onError: (Object failure, StackTrace trace) {
            if (generation != _generation) return;
            error = ErrorHandler.fromApiException(
              failure is ApiException
                  ? failure
                  : const ApiException(message: 'Invalid server response'),
            );
          },
        )
        .whenComplete(() {
          if (generation == _generation) {
            _pending = null;
            notifyListeners();
          }
        });
    _pending = result;
    notifyListeners();
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    data = null;
    _pending = null;
    super.dispose();
  }
}

class DashboardController {
  DashboardController(this.service, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final DashboardService service;
  final DateTime Function() _clock;
  DateTime get today => indiaToday(_clock());
  final financial = DashboardSection<Analytics>();
  final performance = DashboardSection<Analytics>();
  final workforce = DashboardSection<LabourSummary>();
  final operations = DashboardSection<Schedule>();
  final upcoming = DashboardSection<Upcoming>();
  ReportFilter financialFilter = monthToDate;
  ReportFilter workforceFilter = monthToDate;
  Basis basis = Basis.event;
  Comparison comparison = Comparison.mom;

  Future<void> load({bool force = false}) async {
    await Future.wait([
      loadFinancial(force: force),
      loadPerformance(force: force),
      loadWorkforce(force: force),
      loadOperations(force: force),
      loadUpcoming(force: force),
    ]);
  }

  Future<void> loadFinancial({bool force = false}) => financial.read(
    (today, financialFilter, basis),
    () => service.analytics(financialFilter, basis),
    force: force,
  );

  // Use a complete historical comparison when its matching prior
  // calendar period is selected. Otherwise compare equivalent elapsed days.
  ReportFilter get _performanceRange => switch (comparison) {
    Comparison.wow when financialFilter.period == FinancialPeriod.lastWeek =>
      financialFilter,
    Comparison.mom when financialFilter.period == FinancialPeriod.lastMonth =>
      financialFilter,
    Comparison.wow => (period: FinancialPeriod.thisWeek, custom: null),
    Comparison.mom => monthToDate,
    Comparison.yoy =>
      financialFilter.period == FinancialPeriod.allTime
          ? monthToDate
          : financialFilter,
  };
  Future<void> loadPerformance({bool force = false}) {
    final range = _performanceRange;
    return performance.read(
      (today, range, basis, comparison),
      () => service.analytics(range, basis, comparison: comparison),
      force: force,
    );
  }

  Future<void> loadWorkforce({bool force = false}) => workforce.read(
    (today, workforceFilter),
    () => service.workforce(workforceFilter),
    force: force,
  );

  Future<void> loadOperations({bool force = false}) {
    final query = (
      range: eventRange(EventPeriod.today, today),
      status: null,
      staff: null,
      future: false,
      offset: 0,
      search: '',
    );
    return operations.read(query, () => service.calendar(query), force: force);
  }

  Future<void> loadUpcoming({bool force = false}) =>
      upcoming.read(today, service.upcoming, force: force);

  Future<void> selectFinancialPeriod(ReportFilter filter) async {
    final previous = _performanceRange;
    financialFilter = filter;
    await Future.wait([
      loadFinancial(),
      if (_performanceRange != previous) loadPerformance(),
    ]);
  }

  Future<void> selectBasis(Basis next) async {
    basis = next;
    await Future.wait([loadFinancial(), loadPerformance()]);
  }

  Future<void> selectComparison(Comparison next) {
    comparison = next;
    return loadPerformance();
  }

  Future<void> selectWorkforcePeriod(ReportFilter filter) {
    workforceFilter = filter;
    return loadWorkforce();
  }

  void dispose() {
    financial.dispose();
    performance.dispose();
    workforce.dispose();
    operations.dispose();
    upcoming.dispose();
  }
}
