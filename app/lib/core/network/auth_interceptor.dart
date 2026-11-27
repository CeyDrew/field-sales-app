import 'package:dio/dio.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/network/token_refresher.dart';
import 'package:field_sales/features/auth/data/session_store.dart';

/// Attaches the bearer token, refreshes it ahead of expiry, and on a 401
/// refreshes once and replays the request. Network errors during refresh do
/// not sign the user out: offline is normal for this app.
///
/// Deliberately a plain [Interceptor]: a [QueuedInterceptor] that awaits a
/// replay inside onError deadlocks when the replay itself fails.
final class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required SessionStore store,
    required TokenRefresher refresher,
    required Dio client,
    required void Function() onSessionExpired,
    DateTime Function()? clock,
  }) : _store = store,
       _refresher = refresher,
       _client = client,
       _onSessionExpired = onSessionExpired,
       _clock = clock ?? DateTime.now;

  static const skipAuth = 'skipAuth';
  static const _retried = 'authRetried';

  final SessionStore _store;
  final TokenRefresher _refresher;
  final Dio _client;
  final void Function() _onSessionExpired;
  final DateTime Function() _clock;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[skipAuth] == true) return handler.next(options);

    var tokens = await _store.tokens();
    if (tokens != null && tokens.accessExpiresSoon(_clock())) {
      try {
        tokens = await _refresher.refresh();
      } on SessionExpiredFailure {
        _onSessionExpired();
        return handler.reject(
          DioException(
            requestOptions: options,
            error: const SessionExpiredFailure(),
          ),
        );
      } on Object {
        // Offline: send with the old token; the 401 path retries later.
      }
    }
    if (tokens != null) {
      options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        options.extra[skipAuth] == true ||
        options.extra[_retried] == true) {
      return handler.next(err);
    }

    final sent = options.headers['Authorization'] as String?;
    try {
      final tokens = await _refresher.refresh(
        staleAccessToken: sent?.replaceFirst('Bearer ', ''),
      );
      final retry = options.copyWith(
        headers: {
          ...options.headers,
          'Authorization': 'Bearer ${tokens.accessToken}',
        },
        extra: {...options.extra, _retried: true, skipAuth: true},
      );
      handler.resolve(await _client.fetch<dynamic>(retry));
    } on SessionExpiredFailure {
      _onSessionExpired();
      handler.next(err);
    } on DioException catch (e) {
      handler.next(e);
    } on ApiFailure {
      // Refresh failed for a transient reason; keep the session.
      handler.next(err);
    }
  }
}
