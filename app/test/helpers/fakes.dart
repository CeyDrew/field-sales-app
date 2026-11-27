import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:field_sales/features/auth/domain/auth_models.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';

const testUser = AppUser(
  id: 'u1',
  email: 'temsilci@erp.local',
  fullName: 'Ayşe Demir',
  roles: ['SatisTemsilcisi'],
  salesRepresentativeId: 1,
  canSeeFinancials: true,
);

final testNow = DateTime.utc(2026, 11, 27, 9);

AuthTokens tokens(
  String access, {
  String? refresh,
  Duration accessLife = const Duration(minutes: 15),
}) => AuthTokens(
  accessToken: access,
  accessTokenExpiresAt: testNow.add(accessLife),
  refreshToken: refresh ?? 'refresh-$access',
  refreshTokenExpiresAt: testNow.add(const Duration(days: 7)),
);

AuthSession session(String access) =>
    AuthSession(tokens: tokens(access), user: testUser);

/// Session controller pinned to a fixed state for widget tests.
class FixedSessionController extends SessionController {
  FixedSessionController(this.initial);

  final AuthState initial;

  @override
  Future<AuthState> build() async => initial;
}

typedef FakeHandler = Future<FakeResponse> Function(RequestOptions options);

final class FakeResponse {
  const FakeResponse(this.statusCode, [this.body]);

  final int statusCode;
  final Object? body;
}

/// In-process HTTP adapter: lets tests script server answers per request.
final class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final FakeHandler handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    // Read the body like a real socket would, so multipart file handles close.
    await requestStream?.drain<void>();
    final response = await handler(options);
    return ResponseBody.fromString(
      response.body == null ? '' : jsonEncode(response.body),
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const testDriver = AppUser(
  id: 'd1',
  email: 'surucu@erp.local',
  fullName: 'Mert Sürücü',
  roles: ['Surucu'],
  driverId: 1,
);
