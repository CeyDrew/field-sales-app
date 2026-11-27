import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

String? go(AuthState? state, String location) =>
    authRedirect(state, Uri.parse(location));

void main() {
  test('every session state has one home', () {
    expect(go(null, Routes.today), Routes.splash);
    expect(go(const SignedOut(), Routes.today), Routes.login);
    expect(go(const NeedsPin(testUser), Routes.login), Routes.pinSetup);
    expect(go(const Locked(testUser), Routes.today), Routes.lock);
  });

  test('signed-in users leave the gates but keep deep links', () {
    expect(go(const SignedIn(testUser), Routes.login), Routes.today);
    expect(go(const SignedIn(testUser), Routes.lock), Routes.today);
    expect(go(const SignedIn(testUser), '/orders/12'), isNull);
  });

  test('a deep link survives the lock screen', () {
    final toLock = go(const Locked(testUser), '/orders/12');
    expect(toLock, '/lock?from=%2Forders%2F12');

    expect(go(const Locked(testUser), toLock!), isNull, reason: 'no loop');
    expect(go(const SignedIn(testUser), toLock), '/orders/12');
  });

  test('no redirect loop when already on the target', () {
    expect(go(const SignedOut(), Routes.login), isNull);
  });

  test('drivers land on deliveries and cannot open sales screens', () {
    expect(go(const SignedIn(testDriver), Routes.login), Routes.deliveries);
    expect(go(const SignedIn(testDriver), '/customers/4'), Routes.deliveries);
    expect(go(const SignedIn(testDriver), Routes.sync), isNull);
    expect(go(const SignedIn(testUser), '/deliveries/3'), Routes.today);
  });
}
