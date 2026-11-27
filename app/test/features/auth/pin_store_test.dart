import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/features/auth/data/pin_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemorySecureStore storage;
  late PinStore pins;

  setUp(() {
    storage = MemorySecureStore();
    pins = PinStore(storage, iterations: 50);
  });

  test('verifies the right PIN and rejects others', () async {
    await pins.setPin('2468');

    expect(await pins.verify('2468'), isTrue);
    expect(await pins.verify('1357'), isFalse);
  });

  test('stores a salted hash, never the PIN itself', () async {
    await pins.setPin('2468');
    final first = storage.values.values.single;
    await pins.setPin('2468');

    expect(first, isNot(contains('2468')));
    expect(storage.values.values.single, isNot(first), reason: 'new salt');
  });

  test('cleared PIN no longer verifies', () async {
    await pins.setPin('2468');
    await pins.clear();

    expect(await pins.hasPin(), isFalse);
    expect(await pins.verify('2468'), isFalse);
  });
}
