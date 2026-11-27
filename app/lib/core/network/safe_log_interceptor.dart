import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Logs method, path, status and duration only. Bodies, headers and query
/// strings can carry tokens or customer data, so they are never printed.
final class SafeLogInterceptor extends Interceptor {
  SafeLogInterceptor({void Function(String)? sink})
    : _sink = sink ?? ((line) => debugPrint(line));

  static const _startedAt = 'log.startedAt';

  final void Function(String) _sink;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startedAt] = DateTime.now();
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _log(response.requestOptions, '${response.statusCode}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _log(err.requestOptions, '${err.response?.statusCode ?? err.type.name}');
    handler.next(err);
  }

  void _log(RequestOptions options, String outcome) {
    if (!kDebugMode) return;
    final started = options.extra[_startedAt] as DateTime?;
    final ms = started == null
        ? '?'
        : DateTime.now().difference(started).inMilliseconds;
    _sink('[http] ${options.method} ${options.uri.path} -> $outcome (${ms}ms)');
  }
}
