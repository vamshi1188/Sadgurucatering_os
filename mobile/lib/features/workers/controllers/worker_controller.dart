import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/worker.dart';
import '../services/worker_service_contract.dart';

class WorkerController extends ChangeNotifier {
  WorkerController(this._service);

  final WorkerServiceContract _service;

  List<Worker> _workers = const [];

  AppError? _error;

  bool _isLoading = false;
  bool _isMutating = false;
  bool _isDisposed = false;
  bool _hasLoaded = false;
  bool _isStale = false;

  String _search = '';
  bool _activeOnly = false;

  int _loadVersion = 0;

  List<Worker> get workers => List.unmodifiable(_workers);

  AppError? get error => _error;

  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;
  bool get hasLoaded => _hasLoaded;
  bool get isStale => _isStale;

  bool get isBusy => _isLoading || _isMutating;
  bool get isEmpty => _workers.isEmpty;

  String get search => _search;
  bool get activeOnly => _activeOnly;

  int get activeWorkerCount => _workers.where((worker) => worker.active).length;

  int get inactiveWorkerCount =>
      _workers.where((worker) => !worker.active).length;

  // Load workers with optional search and status filters.
  Future<void> load({String? search, bool? activeOnly}) async {
    if (_isDisposed || _isMutating) {
      return;
    }

    final nextSearch = search?.trim() ?? _search;
    final nextActiveOnly = activeOnly ?? _activeOnly;

    final filtersChanged =
        nextSearch != _search || nextActiveOnly != _activeOnly;

    _search = nextSearch;
    _activeOnly = nextActiveOnly;

    if (filtersChanged) {
      _workers = const [];
      _hasLoaded = false;
    }

    final version = ++_loadVersion;

    _isLoading = true;
    _error = null;

    _notify();

    try {
      final workers = await _service.getWorkers(
        search: nextSearch,
        activeOnly: nextActiveOnly,
      );

      if (_isDisposed || version != _loadVersion) {
        return;
      }

      _workers = List.unmodifiable(workers);
      _hasLoaded = true;
      _isStale = false;
    } on ApiException catch (exception) {
      if (_isDisposed || version != _loadVersion) {
        return;
      }

      _error = ErrorHandler.fromApiException(exception);
      _isStale = true;
    } finally {
      if (!_isDisposed && version == _loadVersion) {
        _isLoading = false;
        _notify();
      }
    }
  }

  Future<void> refresh() => load();

  Future<void> retry() => load();

  Future<void> searchWorkers(String value) {
    return load(search: value);
  }

  Future<void> setActiveOnly(bool value) {
    return load(activeOnly: value);
  }

  Future<void> clearFilters() {
    return load(search: '', activeOnly: false);
  }

  // Retrieve a worker from the currently loaded list.
  Worker? findWorker(int workerId) {
    for (final worker in _workers) {
      if (worker.id == workerId) {
        return worker;
      }
    }

    return null;
  }

  // Register a new worker.
  Future<Worker?> createWorker({
    required String name,
    String? phone,
    String? address,
    String? defaultRole,
  }) {
    return _runMutation(
      () => _service.createWorker(
        name: name,
        phone: phone,
        address: address,
        defaultRole: defaultRole,
      ),
    );
  }

  // Replace editable worker information.
  Future<Worker?> updateWorker({
    required int workerId,
    required String name,
    required bool active,
    String? phone,
    String? address,
    String? defaultRole,
  }) {
    return _runMutation(
      () => _service.updateWorker(
        workerId: workerId,
        name: name,
        active: active,
        phone: phone,
        address: address,
        defaultRole: defaultRole,
      ),
    );
  }

  // Activate or deactivate a worker.
  Future<Worker?> setWorkerActive({
    required int workerId,
    required bool active,
  }) {
    return _runMutation(
      () => _service.setWorkerActive(workerId: workerId, active: active),
    );
  }

  // Execute a mutation while preventing repeated submissions.
  Future<Worker?> _runMutation(Future<Worker> Function() operation) async {
    if (_isDisposed || isBusy) {
      return null;
    }

    _isMutating = true;
    _error = null;

    _notify();

    try {
      final worker = await operation();

      if (_isDisposed) {
        return worker;
      }

      // Refresh the directory using the current filters.
      try {
        final workers = await _service.getWorkers(
          search: _search,
          activeOnly: _activeOnly,
        );

        if (!_isDisposed) {
          _workers = List.unmodifiable(workers);
          _hasLoaded = true;
          _isStale = false;
        }
      } on ApiException catch (exception) {
        if (!_isDisposed) {
          _error = ErrorHandler.fromApiException(exception);

          _isStale = true;
        }
      }

      // Return the saved worker even if refreshing
      // the directory failed.
      return worker;
    } on ApiException catch (exception) {
      if (!_isDisposed) {
        _error = ErrorHandler.fromApiException(exception);

        _isStale = true;
      }

      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _notify();
      }
    }
  }

  void clearError() {
    if (_isDisposed || _error == null) {
      return;
    }

    _error = null;
    _notify();
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadVersion++;

    super.dispose();
  }
}
