import 'package:dio/dio.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/network/auth_interceptor.dart';
import 'package:field_sales/core/network/safe_log_interceptor.dart';
import 'package:field_sales/core/network/token_refresher.dart';
import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/features/auth/data/auth_api.dart';
import 'package:field_sales/features/auth/data/pin_store.dart';
import 'package:field_sales/features/auth/data/session_store.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'network_providers.g.dart';

@Riverpod(keepAlive: true)
DateTime Function() clock(Ref ref) => DateTime.now;

@Riverpod(keepAlive: true)
SessionStore sessionStore(Ref ref) =>
    SessionStore(ref.watch(secureStoreProvider));

@Riverpod(keepAlive: true)
PinStore pinStore(Ref ref) => PinStore(ref.watch(secureStoreProvider));

Dio _baseDio(AppConfig config) => Dio(
  BaseOptions(
    baseUrl: config.apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 30),
    contentType: Headers.jsonContentType,
  ),
)..interceptors.add(SafeLogInterceptor());

@Riverpod(keepAlive: true)
AuthApi authApi(Ref ref) => AuthApi(_baseDio(ref.watch(appConfigProvider)));

@Riverpod(keepAlive: true)
TokenRefresher tokenRefresher(Ref ref) => TokenRefresher(
  store: ref.watch(sessionStoreProvider),
  refresh: ref.watch(authApiProvider).refresh,
  clock: ref.watch(clockProvider),
);

/// The authenticated client every feature API uses.
@Riverpod(keepAlive: true)
Dio apiClient(Ref ref) {
  final dio = _baseDio(ref.watch(appConfigProvider));
  dio.interceptors.insert(
    0,
    AuthInterceptor(
      store: ref.watch(sessionStoreProvider),
      refresher: ref.watch(tokenRefresherProvider),
      client: dio,
      clock: ref.watch(clockProvider),
      onSessionExpired: () =>
          ref.read(sessionControllerProvider.notifier).expire(),
    ),
  );
  return dio;
}
