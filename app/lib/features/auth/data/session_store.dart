import 'dart:convert';

import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/features/auth/domain/auth_models.dart';

/// Persists tokens and the signed-in user in secure storage and keeps an
/// in-memory copy so every request does not hit the keystore.
final class SessionStore {
  SessionStore(this._store);

  static const _tokensKey = 'auth.tokens';
  static const _userKey = 'auth.user';

  final SecureStore _store;
  AuthTokens? _tokens;
  bool _loaded = false;

  Future<AuthTokens?> tokens() async {
    if (!_loaded) {
      final raw = await _store.read(_tokensKey);
      _tokens = raw == null
          ? null
          : AuthTokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      _loaded = true;
    }
    return _tokens;
  }

  Future<AppUser?> user() async {
    final raw = await _store.read(_userKey);
    return raw == null
        ? null
        : AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveTokens(AuthTokens tokens) async {
    _tokens = tokens;
    _loaded = true;
    await _store.write(_tokensKey, jsonEncode(tokens.toJson()));
  }

  Future<void> save(AuthSession session) async {
    await saveTokens(session.tokens);
    await _store.write(_userKey, jsonEncode(session.user.toJson()));
  }

  Future<void> clear() async {
    _tokens = null;
    _loaded = true;
    await _store.delete(_tokensKey);
    await _store.delete(_userKey);
  }
}
