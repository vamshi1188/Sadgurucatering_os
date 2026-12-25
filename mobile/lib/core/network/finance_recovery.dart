import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_exception.dart';

/// Immutable exact payload. Only these already-idempotent endpoints may be
/// replayed. The slot never contains a session token or payment credentials.
class FinanceIntent {
  FinanceIntent(String path, Object? data)
    : encoded = jsonEncode({'path': path, 'body': data}) {
    _validate();
  }
  FinanceIntent.restore(this.encoded) {
    _validate();
  }
  final String encoded;
  Map<String, dynamic> get _record =>
      jsonDecode(encoded) as Map<String, dynamic>;
  String get path => _record['path'] as String;
  Map<String, dynamic> get body => _record['body'] as Map<String, dynamic>;
  String get requestId => body['request_id'] as String;

  static bool protects(String path) =>
      RegExp(r'^/events/[1-9][0-9]*/income$').hasMatch(path) ||
      const {
        '/owners/expenses',
        '/owners/settlements',
        '/owners/reversals',
      }.contains(path);

  void _validate() {
    if (!protects(path) ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        ).hasMatch(requestId) ||
        requestId == '00000000-0000-0000-0000-000000000000') {
      throw const FormatException('Invalid financial intent');
    }
  }
}

/// One durable unresolved write per owner and server. No POST on restore.
/// Same namespace and flush channel as the existing worker payment recovery,
/// but a separate storage key. Never regenerate a pending request UUID.
class FinanceRecovery extends ChangeNotifier {
  FinanceRecovery({
    required String environment,
    required int userId,
    required this.isCurrent,
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(
        resetOnError: false,
        storageNamespace: 'worker_intents',
      ),
    ),
    Future<void> Function()? flush,
  }) : _flushOverride = flush,
       _key =
           'finance_write_v1_${userId}_${base64Url.encode(utf8.encode(environment))}';

  final bool Function() isCurrent;
  final FlutterSecureStorage _storage;
  final Future<void> Function()? _flushOverride;
  final String _key;
  static Future<void>? _last;
  FinanceIntent? _pending;
  FinanceIntent? get pending => _pending;
  bool busy = false, ready = false, failed = false;
  bool _disposed = false;
  static const unavailable = ApiException(
    code: 'FINANCE_RECOVERY_REQUIRED',
    message: 'Review the unresolved financial record in Finance.',
  );

  bool get active => !_disposed && isCurrent();
  void _guard() {
    if (!active) throw unavailable;
  }

  Future<void> _flush() async {
    if (_flushOverride case final flush?) {
      await flush();
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      const channel = MethodChannel('sadguru/worker_payments');
      if (await channel.invokeMethod<bool>('flush') != true) {
        throw unavailable;
      }
    }
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    _guard();
    if (busy) throw unavailable;
    busy = true;
    failed = false;
    notifyListeners();
    final task = (_last ?? Future<void>.value()).then((_) {
      _guard();
      return action();
    });
    final queued = _last = task.then<void>((_) {}, onError: (Object _) {});
    try {
      return await task;
    } on ApiException {
      failed = !ready || _pending != null;
      rethrow;
    } catch (_) {
      ready = false;
      failed = true;
      throw unavailable;
    } finally {
      if (identical(_last, queued)) _last = null;
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> restore() async {
    if (busy || !active) return;
    try {
      await _exclusive(() async {
        final raw = await _storage.read(key: _key);
        _guard();
        _pending = raw == null ? null : FinanceIntent.restore(raw);
        ready = true;
      });
    } on ApiException {
      // A failed or corrupt store must not silently allow a fresh transaction.
    }
  }

  Future<void> _clear() async {
    try {
      await _storage.delete(key: _key);
      await _flush();
      _pending = null;
    } catch (_) {
      // The server-confirmed write is still successful. Reconcile storage
      // before accepting a new request; never invite a duplicate POST.
      ready = false;
      failed = true;
    }
  }

  Future<T> record<T>(
    FinanceIntent intent,
    Future<T> Function(FinanceIntent, bool Function()) send,
  ) => _exclusive(() async {
    if (!ready) throw unavailable;
    final raw = await _storage.read(key: _key);
    _guard();
    if (raw != _pending?.encoded) {
      ready = false;
      throw unavailable;
    }
    final retry = raw != null;
    if (retry && raw != intent.encoded) throw unavailable;
    if (!retry) {
      await _storage.write(key: _key, value: intent.encoded);
      _pending = intent;
      if (await _storage.read(key: _key) != intent.encoded) {
        ready = false;
        throw unavailable;
      }
    }
    await _flush();
    _guard();
    final T saved;
    try {
      saved = await send(intent, () => active);
    } on ApiException catch (e) {
      // Only a definite first-attempt rejection may clear the slot. A later
      // rejection cannot establish the outcome of the earlier attempt.
      if (!retry &&
          const {400, 403, 404, 422}.contains(e.statusCode) &&
          const {
            'INVALID_REQUEST',
            'FORBIDDEN',
            'NOT_FOUND',
          }.contains(e.code)) {
        await _clear();
        rethrow;
      }
      throw unavailable;
    }
    await _clear();
    return saved;
  });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
