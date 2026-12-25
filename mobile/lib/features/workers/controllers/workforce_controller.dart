import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/workforce_report.dart';
import '../services/workforce_service.dart';

class WorkforceController extends ChangeNotifier {
  WorkforceController(
    this.service, {
    this.workerId,
    WorkRange? initialRange,
    WorkSection? initialSection,
    String initialFilter = '',
  }) : range = initialRange ?? periodRange(WorkPeriod.thisMonth),
       section =
           initialSection ??
           (workerId == null ? WorkSection.directory : WorkSection.overview) {
    _defaults();
    if (initialFilter.isNotEmpty) filter = initialFilter;
  }

  final WorkforceReports service;
  final int? workerId;
  WorkRange range;
  WorkSection section;
  String search = '', filter = '', sort = '';
  int top = 10;
  WorkforceSummary? summary;
  ReportPage? result;
  AppError? error;
  bool loading = false;
  bool _disposed = false;
  int _version = 0;
  int revision = 0;

  bool get stale => error != null && (summary != null || result != null);
  bool get more =>
      result?.hasMore == true && (section != WorkSection.rankings || top == 0);
  WorkQuery get query => (
    range: range,
    workerId: workerId,
    section: section,
    search: search,
    filter: filter,
    sort: sort,
    size: section == WorkSection.rankings && top > 0 ? top : 20,
  );

  void _defaults() {
    search = '';
    filter = switch (section) {
      WorkSection.directory || WorkSection.events => 'all',
      WorkSection.unconfirmed => 'unconfirmed',
      _ => '',
    };
    sort = switch (section) {
      WorkSection.directory || WorkSection.rankings => 'earned',
      WorkSection.outstanding => 'outstanding',
      WorkSection.activity => 'recent',
      _ => '',
    };
  }

  // An earlier search or a debtor-only list must not hide a new assignment
  // when returning from Events. Keep the chosen date window.
  void invalidateDirectory() {
    if (_disposed || workerId != null) return;
    _version++;
    loading = false;
    section = WorkSection.directory;
    _defaults();
    result = null;
    summary = null;
    error = null;
  }

  Future<void> changePeriod(WorkRange next) {
    range = next;
    summary = null;
    result = null;
    return refresh();
  }

  Future<void> select(WorkSection next) {
    if (next == section) return Future.value();
    section = next;
    _defaults();
    result = null;
    return refresh();
  }

  Future<void> refine({
    String? search,
    String? filter,
    String? sort,
    int? top,
  }) {
    this.search = search ?? this.search;
    this.filter = filter ?? this.filter;
    this.sort = sort ?? this.sort;
    this.top = top ?? this.top;
    result = null;
    return _load(updateSummary: loading || summary == null || error != null);
  }

  Future<void> refresh() => _load(updateSummary: true);
  Future<void> loadMore() async {
    if (!loading && more) await _load(append: true);
  }

  Future<void> _load({bool updateSummary = false, bool append = false}) async {
    if (_disposed) return;
    final version = ++_version;
    final request = query;
    final previous = result;
    loading = true;
    error = null;
    notifyListeners();
    try {
      WorkforceSummary? nextSummary;
      ReportPage? next;
      await Future.wait<void>([
        if (updateSummary)
          service.summary(request.range, workerId).then((value) {
            nextSummary = value;
          }),
        if (request.section != WorkSection.overview)
          service.list(request, append ? previous!.page + 1 : 1).then((value) {
            next = value;
          }),
      ]);
      if (version != _version) return;
      summary = nextSummary ?? summary;
      if (updateSummary) revision++;
      final page = next;
      result = append && page != null
          ? ReportPage(
              items: [...previous!.items, ...page.items],
              page: page.page,
              pages: page.pages,
            )
          : page;
    } on ApiException catch (e) {
      if (version == _version) error = ErrorHandler.fromApiException(e);
    } finally {
      if (version == _version) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _version++;
    super.dispose();
  }
}

class WorkerProfileController extends WorkforceController {
  WorkerProfileController(
    super.service,
    int id,
    WorkRange range, {
    bool outstanding = false,
  }) : super(
         workerId: id,
         initialRange: range,
         initialSection: outstanding
             ? WorkSection.events
             : WorkSection.overview,
         initialFilter: outstanding ? 'outstanding' : '',
       );
}
