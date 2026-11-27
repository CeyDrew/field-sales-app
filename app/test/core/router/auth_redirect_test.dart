import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  test('every session state has one home', () {
    expect(authRedirect(null, Routes.today), Routes.splash);
    expect(authRedirect(const SignedOut(), Routes.orders), Routes.login);
    expect(
      authRedirect(const NeedsPin(testUser), Routes.login),
      Routes.pinSetup,
    );
    expect(authRedirect(const Locked(testUser), Routes.today), Routes.lock);
  });

  test('signed-in users leave the gates but keep deep links', () {
    expect(authRedirect(const SignedIn(testUser), Routes.login), Routes.today);
    expect(authRedirect(const SignedIn(testUser), Routes.lock), Routes.today);
    expect(authRedirect(const SignedIn(testUser), Routes.orders), isNull);
  });

  test('no redirect loop when already on the target', () {
    expect(authRedirect(const SignedOut(), Routes.login), isNull);
  });

  test('drivers land on deliveries and cannot open sales screens', () {
    expect(
      authRedirect(const SignedIn(testDriver), Routes.login),
      Routes.deliveries,
    );
    expect(
      authRedirect(const SignedIn(testDriver), '/customers/4'),
      Routes.deliveries,
    );
    expect(authRedirect(const SignedIn(testDriver), Routes.sync), isNull);
    expect(
      authRedirect(const SignedIn(testUser), '/deliveries/3'),
      Routes.today,
    );
  });
}
