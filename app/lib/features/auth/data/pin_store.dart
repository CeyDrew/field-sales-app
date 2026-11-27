import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:field_sales/core/storage/secure_store.dart';

/// Offline session lock. The PIN never leaves the device and is stored only
/// as an iterated, salted HMAC-SHA256 so a dumped keystore entry is not the PIN.
final class PinStore {
  PinStore(this._store, {Random? random, this.iterations = 10000})
    : _random = random ?? Random.secure();

  static const _key = 'auth.pin';
  static const maxAttempts = 5;

  final SecureStore _store;
  final Random _random;
  final int iterations;

  Future<bool> hasPin() async => await _store.read(_key) != null;

  Future<void> setPin(String pin) async {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final hash = _derive(pin, salt);
    await _store.write(_key, '${base64Encode(salt)}:${base64Encode(hash)}');
  }

  Future<bool> verify(String pin) async {
    final stored = await _store.read(_key);
    if (stored == null) return false;
    final [salt, expected] = stored.split(':').map(base64Decode).toList();
    return _constantTimeEquals(_derive(pin, salt), expected);
  }

  Future<void> clear() => _store.delete(_key);

  List<int> _derive(String pin, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var block = hmac.convert(salt).bytes;
    for (var i = 1; i < iterations; i++) {
      block = hmac.convert(block).bytes;
    }
    return block;
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
