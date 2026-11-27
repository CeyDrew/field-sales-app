import 'package:dio/dio.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/network/auth_interceptor.dart';
import 'package:field_sales/core/network/token_refresher.dart';
import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/features/auth/data/session_store.dart';
import 'package:field_sales/features/auth/domain/auth_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  late SessionStore store;
  late int refreshCalls;
  late Future<AuthSession> Function(String) refreshImpl;
  late bool expired;

  Dio buildClient(FakeHandler handler) {
    final dio = Dio(BaseOptions(baseUrl: 'http://api'))
      ..httpClientAdapter = FakeAdapter(handler);
    final refresher = TokenRefresher(
      store: store,
      clock: () => testNow,
      refresh: (token) {
        refreshCalls++;
        return refreshImpl(token);
      },
    );
    dio.interceptors.add(
      AuthInterceptor(
        store: store,
        refresher: refresher,
        client: dio,
        clock: () => testNow,
        onSessionExpired: () => expired = true,
      ),
    );
    return dio;
  }

  /// Server that accepts only the `fresh` access token.
  Future<FakeResponse> server(RequestOptions o) async =>
      o.headers['Authorization'] == 'Bearer fresh'
      ? const FakeResponse(200, {'ok': true})
      : const FakeResponse(401, {'title': 'expired'});

  setUp(() async {
    store = SessionStore(MemorySecureStore());
    await store.save(session('stale'));
    refreshCalls = 0;
    expired = false;
    refreshImpl = (token) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return session('fresh');
    };
  });

  test('five parallel 401s trigger exactly one refresh', () async {
    final dio = buildClient(server);

    final results = await Future.wait(
      List.generate(5, (i) => dio.get<Map<String, dynamic>>('/data/$i')),
    );

    expect(results.map((r) => r.statusCode), everyElement(200));
    expect(refreshCalls, 1);
    expect((await store.tokens())!.accessToken, 'fresh');
  });

  test('refreshes ahead of expiry instead of waiting for a 401', () async {
    await store.saveTokens(
      tokens('stale', accessLife: const Duration(seconds: 10)),
    );
    final dio = buildClient(server);

    await dio.get<void>('/data');

    expect(refreshCalls, 1);
  });

  test('rejected refresh token ends the session', () async {
    refreshImpl = (_) async =>
        throw const UnauthorizedFailure('refresh revoked');
    final dio = buildClient(server);

    await expectLater(dio.get<void>('/data'), throwsA(isA<DioException>()));
    expect(expired, isTrue);
  });

  test('network failure during refresh keeps the session', () async {
    refreshImpl = (_) async => throw const NetworkFailure('offline');
    final dio = buildClient(server);

    await expectLater(dio.get<void>('/data'), throwsA(isA<DioException>()));
    expect(expired, isFalse);
    expect(await store.tokens(), isNotNull);
  });

  test('requests marked skipAuth carry no token', () async {
    final adapter = FakeAdapter((_) async => const FakeResponse(200));
    final dio = buildClient(server)..httpClientAdapter = adapter;

    await dio.get<void>(
      '/public',
      options: Options(extra: {AuthInterceptor.skipAuth: true}),
    );

    expect(adapter.requests.single.headers['Authorization'], isNull);
  });
}
