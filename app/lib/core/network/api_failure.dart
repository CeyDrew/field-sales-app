import 'package:dio/dio.dart';

/// Every network error is translated into one of these before it leaves the
/// data layer, so callers can switch exhaustively instead of inspecting Dio.
sealed class ApiFailure implements Exception {
  const ApiFailure(this.message);

  final String message;

  /// Network-level failures are retried later; the others need a decision.
  bool get isTransient => switch (this) {
    NetworkFailure() || ServerFailure() => true,
    _ => false,
  };

  static ApiFailure from(Object error) {
    if (error is ApiFailure) return error;
    if (error is! DioException) return ServerFailure(error.toString());
    if (error.error is ApiFailure) return error.error! as ApiFailure;

    final response = error.response;
    if (response == null) return NetworkFailure(error.message ?? 'network');

    final data = response.data;
    final body = data is Map<String, dynamic>
        ? data
        : const <String, dynamic>{};
    final detail =
        (body['detail'] ?? body['title'] ?? 'HTTP ${response.statusCode}')
            as String;
    return switch (response.statusCode) {
      401 => UnauthorizedFailure(detail),
      403 => ForbiddenFailure(detail),
      404 => NotFoundFailure(detail),
      409 => ConflictFailure(detail, body),
      400 || 422 => ValidationFailure(detail, _errors(body['errors'])),
      final code? when code >= 500 => ServerFailure(detail),
      _ => ServerFailure(detail),
    };
  }

  static Map<String, List<String>> _errors(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in raw.entries)
        '$key': [if (value is List) ...value.map((v) => '$v') else '$value'],
    };
  }

  @override
  String toString() => 'ApiFailure: $message';
}

final class NetworkFailure extends ApiFailure {
  const NetworkFailure(super.message);
}

final class UnauthorizedFailure extends ApiFailure {
  const UnauthorizedFailure(super.message);
}

final class ForbiddenFailure extends ApiFailure {
  const ForbiddenFailure(super.message);
}

final class NotFoundFailure extends ApiFailure {
  const NotFoundFailure(super.message);
}

final class ConflictFailure extends ApiFailure {
  const ConflictFailure(super.message, this.body);

  final Map<String, dynamic> body;
}

final class ValidationFailure extends ApiFailure {
  const ValidationFailure(super.message, this.errors);

  final Map<String, List<String>> errors;
}

final class ServerFailure extends ApiFailure {
  const ServerFailure(super.message);
}

/// The server rejected the refresh token (or it expired): sign in again.
final class SessionExpiredFailure extends ApiFailure {
  const SessionExpiredFailure() : super('session expired');
}
