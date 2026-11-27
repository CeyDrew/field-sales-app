import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/features/auth/data/auth_api.dart';
import 'package:field_sales/features/auth/data/pin_store.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fakes.dart';

class _MockAuthApi extends Mock implements AuthApi {}

void main() {
  late MemorySecureStore storage;
  late _MockAuthApi api;

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        secureStoreProvider.overrideWithValue(storage),
        authApiProvider.overrideWithValue(api),
        clockProvider.overrideWithValue(() => testNow),
        pinStoreProvider.overrideWith(
          (ref) => PinStore(storage, iterations: 10),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    storage = MemorySecureStore();
    api = _MockAuthApi();
    when(() => api.logout(any())).thenAnswer((_) async {});
  });

  test('starts signed out without a stored session', () async {
    final c = container();

    expect(await c.read(sessionControllerProvider.future), isA<SignedOut>());
  });

  test('login, PIN setup, then a cold start asks for the PIN', () async {
    when(
      () => api.login('temsilci@erp.local', 'Demo123!'),
    ).thenAnswer((_) async => session('a1'));
    final first = container();
    await first.read(sessionControllerProvider.future);
    final controller = first.read(sessionControllerProvider.notifier);

    await controller.login(' temsilci@erp.local ', 'Demo123!');
    expect(first.read(sessionControllerProvider).value, isA<NeedsPin>());

    await controller.setPin('1234');
    expect(first.read(sessionControllerProvider).value, isA<SignedIn>());

    final restarted = container();
    expect(
      await restarted.read(sessionControllerProvider.future),
      isA<Locked>(),
    );
  });

  test('bad credentials surface as UnauthorizedFailure', () async {
    when(
      () => api.login(any(), any()),
    ).thenThrow(const UnauthorizedFailure('bad'));
    final c = container();
    await c.read(sessionControllerProvider.future);

    expect(
      c.read(sessionControllerProvider.notifier).login('a@b.c', 'x'),
      throwsA(isA<UnauthorizedFailure>()),
    );
  });

  group('locked session', () {
    late ProviderContainer c;

    setUp(() async {
      when(() => api.login(any(), any())).thenAnswer((_) async => session('a'));
      c = container();
      await c.read(sessionControllerProvider.future);
      final controller = c.read(sessionControllerProvider.notifier);
      await controller.login('temsilci@erp.local', 'Demo123!');
      await controller.setPin('1234');
      controller.lock();
    });

    test('unlocks offline with the right PIN', () async {
      final ok = await c
          .read(sessionControllerProvider.notifier)
          .unlock('1234');

      expect(ok, isTrue);
      expect(c.read(sessionControllerProvider).value, isA<SignedIn>());
    });

    test('five wrong PINs sign the user out', () async {
      final controller = c.read(sessionControllerProvider.notifier);
      for (var i = 0; i < PinStore.maxAttempts; i++) {
        await controller.unlock('0000');
      }

      expect(c.read(sessionControllerProvider).value, isA<SignedOut>());
      expect(storage.values, isEmpty, reason: 'tokens and PIN wiped');
    });
  });

  test('server-side expiry clears the device and flags it', () async {
    when(() => api.login(any(), any())).thenAnswer((_) async => session('a'));
    final c = container();
    await c.read(sessionControllerProvider.future);
    final controller = c.read(sessionControllerProvider.notifier);
    await controller.login('temsilci@erp.local', 'Demo123!');

    await controller.expire();

    final state = c.read(sessionControllerProvider).value;
    expect(state, isA<SignedOut>());
    expect((state! as SignedOut).expired, isTrue);
  });
}
