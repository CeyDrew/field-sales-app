import 'dart:async';

import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/features/auth/data/session_store.dart';
import 'package:field_sales/features/auth/domain/auth_models.dart';

/// Single-flight token refresh.
///
/// The server rotates refresh tokens and revokes the whole family when an
/// already-used token comes back. If five requests hit 401 together and each
/// refreshed on its own, the second refresh would present a used token and
/// sign the user out. So concurrent callers share one in-flight future, and a
/// caller that arrives after a rotation just takes the new token.
final class TokenRefresher {
  TokenRefresher({
    required SessionStore store,
    required Future<AuthSession> Function(String refreshToken) refresh,
    DateTime Function()? clock,
  }) : _store = store,
       _refresh = refresh,
       _clock = clock ?? DateTime.now;

  final SessionStore _store;
  final Future<AuthSession> Function(String refreshToken) _refresh;
  final DateTime Function() _clock;
  Future<AuthTokens>? _inFlight;

  /// [staleAccessToken] is the token the failed request carried; if the store
  /// already holds a different one, someone else refreshed in the meantime.
  Future<AuthTokens> refresh({String? staleAccessToken}) async {
    if (_inFlight case final pending?) return pending;

    final current = await _store.tokens();
    if (current == null) throw const SessionExpiredFailure();
    if (staleAccessToken != null &&
        current.accessToken != staleAccessToken &&
        !current.accessExpiresSoon(_clock())) {
      return current;
    }
    if (_inFlight case final pending?) return pending;

    final future = _run(current);
    _inFlight = future;
    try {
      return await future;
    } finally {
      _inFlight = null;
    }
  }

  Future<AuthTokens> _run(AuthTokens current) async {
    if (current.refreshExpired(_clock())) throw const SessionExpiredFailure();
    try {
      final session = await _refresh(current.refreshToken);
      await _store.save(session);
      return session.tokens;
    } on UnauthorizedFailure {
      throw const SessionExpiredFailure();
    }
  }
}
