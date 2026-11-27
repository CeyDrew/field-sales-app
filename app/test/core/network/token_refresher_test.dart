import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/network/token_refresher.dart';
import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/features/auth/data/session_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  late SessionStore store;
  late List<String> presented;

  TokenRefresher refresher() => TokenRefresher(
    store: store,
    clock: () => testNow,
    refresh: (token) async {
      presented.add(token);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return session('access-${presented.length}');
    },
  );

  setUp(() async {
    store = SessionStore(MemorySecureStore());
    await store.save(session('old'));
    presented = [];
  });

  test('concurrent callers share one rotation', () async {
    final sut = refresher();

    final results = await Future.wait(List.generate(5, (_) => sut.refresh()));

    expect(presented, ['refresh-old']);
    expect(results.map((t) => t.accessToken).toSet(), {'access-1'});
  });

  test('a caller holding a stale token reuses the newer one', () async {
    final sut = refresher();
    await sut.refresh();

    final again = await sut.refresh(staleAccessToken: 'old');

    expect(presented, hasLength(1), reason: 'used token must not be resent');
    expect(again.accessToken, 'access-1');
  });

  test('no stored session means the session is over', () async {
    await store.clear();

    expect(refresher().refresh(), throwsA(isA<SessionExpiredFailure>()));
  });
}
