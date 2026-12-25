import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/profitability.dart';
import '../services/profitability_service_contract.dart';

class ProfitabilityController extends ChangeNotifier {
  ProfitabilityController({required this.eventId, required this.service});

  final int eventId;
  final ProfitabilityServiceContract service;

  Profitability? _profitability;
  AppError? _error;
  bool _isLoading = false;
  int _request = 0;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _request++;
    super.dispose();
  }

  Profitability? get profitability => _profitability;
  AppError? get error => _error;
  bool get isLoading => _isLoading;

  Future<void> load() async {
    if (_disposed) return;
    final request = ++_request;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final value = await service.getProfitability(eventId);
      if (request == _request) _profitability = value;
    } on ApiException catch (exception) {
      if (request == _request) {
        _error = ErrorHandler.fromApiException(exception);
      }
    } finally {
      if (request == _request) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refresh() => load();

  Future<void> retry() => load();

  void clearError() {
    if (_disposed || _error == null) {
      return;
    }

    _error = null;
    notifyListeners();
  }
}
