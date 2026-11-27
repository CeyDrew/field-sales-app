import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/features/auth/data/pin_store.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'session_controller.g.dart';

@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  @override
  Future<AuthState> build() async {
    final store = ref.watch(sessionStoreProvider);
    final tokens = await store.tokens();
    final user = await store.user();
    if (tokens == null ||
        user == null ||
        tokens.refreshExpired(ref.read(clockProvider)())) {
      await store.clear();
      return const SignedOut();
    }
    // A cold start with a stored session always asks for the PIN first.
    return await ref.read(pinStoreProvider).hasPin()
        ? Locked(user)
        : NeedsPin(user);
  }

  /// Throws an `ApiFailure` on bad credentials or no network.
  Future<void> login(String email, String password) async {
    final session = await ref
        .read(authApiProvider)
        .login(email.trim(), password);
    await ref.read(sessionStoreProvider).save(session);
    await ref.read(pinStoreProvider).clear();
    state = AsyncData(NeedsPin(session.user));
  }

  Future<void> setPin(String pin) async {
    final user = state.value?.user;
    if (user == null) return;
    await ref.read(pinStoreProvider).setPin(pin);
    state = AsyncData(SignedIn(user));
  }

  /// Returns false on a wrong PIN; too many wrong PINs end the session.
  Future<bool> unlock(String pin) async {
    final current = state.value;
    if (current is! Locked) return false;
    if (await ref.read(pinStoreProvider).verify(pin)) {
      state = AsyncData(SignedIn(current.user));
      return true;
    }
    final attempts = current.failedAttempts + 1;
    if (attempts >= PinStore.maxAttempts) {
      await logout();
    } else {
      state = AsyncData(Locked(current.user, failedAttempts: attempts));
    }
    return false;
  }

  void lock() {
    if (state.value case SignedIn(:final user)) {
      state = AsyncData(Locked(user));
    }
  }

  Future<void> logout() async {
    final store = ref.read(sessionStoreProvider);
    final tokens = await store.tokens();
    if (tokens != null) {
      try {
        await ref.read(authApiProvider).logout(tokens.refreshToken);
      } on Object {
        // Offline logout still clears the device; the token expires anyway.
      }
    }
    await _clear();
    state = const AsyncData(SignedOut());
  }

  /// Called by the HTTP layer when the server rejects the refresh token.
  Future<void> expire() async {
    if (state.value is SignedOut) return;
    await _clear();
    state = const AsyncData(SignedOut(expired: true));
  }

  Future<void> _clear() async {
    await ref.read(sessionStoreProvider).clear();
    await ref.read(pinStoreProvider).clear();
  }
}
