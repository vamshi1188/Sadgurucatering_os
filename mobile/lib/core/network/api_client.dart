import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'finance_recovery.dart';
import 'api_response.dart';
import '../storage/secure_storage.dart';

class ApiClient {
  ApiClient({
    required String baseUrl,
    Dio? dio,
    TokenStorage? secureStorage,
    Duration connectTimeout = const Duration(seconds: 10),
    Duration receiveTimeout = const Duration(seconds: 15),
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl,
               followRedirects: false,
               connectTimeout: connectTimeout,
               receiveTimeout: receiveTimeout,
               headers: const {
                 'Accept': 'application/json',
                 'Content-Type': 'application/json',
               },
             ),
           ) {
    _secureStorage = secureStorage;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final String? token;
          try {
            token = await _secureStorage?.readToken();
          } catch (_) {
            handler.reject(DioException(requestOptions: options));
            return;
          }
          // A queued payment may outlive the session that initiated it.
          final guard = options.extra['sessionGuard'] as bool Function()?;
          if (guard != null && !guard()) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
              ),
            );
            return;
          }
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401 &&
              !error.requestOptions.path.endsWith('/auth/login')) {
            // A dashboard request may complete after another user signs in.
            // Only the session whose token was rejected should be expired.
            try {
              final current = await _secureStorage?.readToken();
              final rejected = error.requestOptions.headers['Authorization'];
              if (rejected ==
                  (current == null || current.isEmpty
                      ? null
                      : 'Bearer $current')) {
                await _secureStorage?.clearToken();
                onUnauthorized?.call();
              }
            } catch (_) {
              // Still propagate the original HTTP error if storage is unavailable.
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  static Future<ApiClient> create({
    required String baseUrl,
    Dio? dio,
    TokenStorage? secureStorage,
    Duration connectTimeout = const Duration(seconds: 10),
    Duration receiveTimeout = const Duration(seconds: 15),
  }) async {
    return ApiClient(
      baseUrl: baseUrl,
      dio: dio,
      secureStorage: secureStorage ?? SecureStorage(),
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
    );
  }

  final Dio _dio;
  late final TokenStorage? _secureStorage;
  String get baseUrl => _dio.options.baseUrl;
  TokenStorage? get secureStorage => _secureStorage;

  void Function()? onUnauthorized;

  // Assigned only by the authenticated owner shell. Keep a disposed guard
  // until the next shell is installed, so old routes cannot replay writes.
  FinanceRecovery? financeRecovery;

  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic data)? parser,
  }) {
    return _request(
      () => _dio.get<dynamic>(path, queryParameters: queryParameters),
      parser,
    );
  }

  Future<ApiResponse<T>> post<T>(
    String path, {
    Object? data,
    bool Function()? sessionGuard,
    T Function(dynamic data)? parser,
  }) {
    final recovery = financeRecovery;
    Future<ApiResponse<T>> send(
      String target,
      Object? payload,
      bool Function()? guard,
    ) => _request(
      () => _dio.post<dynamic>(
        target,
        data: payload,
        options: guard == null ? null : Options(extra: {'sessionGuard': guard}),
      ),
      parser,
    );
    if (recovery != null && FinanceIntent.protects(path)) {
      final FinanceIntent intent;
      try {
        intent = FinanceIntent(path, data);
      } catch (_) {
        return Future.error(FinanceRecovery.unavailable);
      }
      return recovery.record(
        intent,
        (saved, active) => send(
          saved.path,
          saved.body,
          () =>
              identical(financeRecovery, recovery) &&
              active() &&
              (sessionGuard?.call() ?? true),
        ),
      );
    }
    return send(path, data, sessionGuard);
  }

  Future<ApiResponse<T>> put<T>(
    String path, {
    Object? data,
    T Function(dynamic data)? parser,
  }) {
    return _request(() => _dio.put<dynamic>(path, data: data), parser);
  }

  Future<ApiResponse<T>> patch<T>(
    String path, {
    String? ifMatch,
    Object? data,
    T Function(dynamic data)? parser,
  }) {
    return _request(
      () => _dio.patch<dynamic>(
        path,
        data: data,
        options: ifMatch == null
            ? null
            : Options(headers: {'If-Match': '"$ifMatch"'}),
      ),
      parser,
    );
  }

  Future<void> delete(String path) async {
    try {
      await _dio.delete<dynamic>(path);
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<ApiResponse<T>> _request<T>(
    Future<Response<dynamic>> Function() request,
    T Function(dynamic data)? parser,
  ) async {
    try {
      final response = await request();

      final body = response.data;

      if (body is! Map<String, dynamic>) {
        throw const ApiException(message: 'Invalid server response');
      }

      if (!body.containsKey('data')) {
        throw const ApiException(message: 'Invalid server response');
      }

      final data = parser == null ? body['data'] as T : parser(body['data']);

      String? requestId;

      final meta = body['meta'];
      if (meta is Map<String, dynamic>) {
        final value = meta['request_id'];
        if (value is String && value.isNotEmpty) {
          requestId = value;
        }
      }

      return ApiResponse<T>(data: data, requestId: requestId);
    } on DioException catch (error) {
      throw _toApiException(error);
    } on ApiException {
      rethrow;
    } on TypeError {
      throw const ApiException(message: 'Invalid server response');
    }
  }

  ApiException _toApiException(DioException error) {
    final statusCode = error.response?.statusCode;
    final body = error.response?.data;

    if (body is Map<String, dynamic>) {
      final errorBody = body['error'];

      if (errorBody is Map<String, dynamic>) {
        final code = errorBody['code'];
        final message = errorBody['message'];

        if (code is String && message is String) {
          return ApiException(
            code: code,
            message: message,
            statusCode: statusCode,
          );
        }
      }
    }

    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return ApiException(
        message: 'The request timed out',
        statusCode: statusCode,
      );
    }

    if (error.type == DioExceptionType.connectionError) {
      return ApiException(
        message: 'Unable to connect to the server',
        statusCode: statusCode,
      );
    }

    return ApiException(
      message: 'Unable to complete the request',
      statusCode: statusCode,
    );
  }
}
