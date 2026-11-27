import 'package:field_sales/features/auth/domain/auth_models.dart';

sealed class AuthState {
  const AuthState();

  AppUser? get user => switch (this) {
    SignedOut() => null,
    NeedsPin(:final user) ||
    Locked(:final user) ||
    SignedIn(:final user) => user,
  };
}

final class SignedOut extends AuthState {
  const SignedOut({this.expired = false});

  /// True when the server ended the session, so the login screen can say so.
  final bool expired;
}

/// Signed in on the server, but no local PIN yet.
final class NeedsPin extends AuthState {
  const NeedsPin(this.user);

  @override
  final AppUser user;
}

/// Session kept, screen locked until the PIN is entered (works offline).
final class Locked extends AuthState {
  const Locked(this.user, {this.failedAttempts = 0});

  @override
  final AppUser user;
  final int failedAttempts;
}

final class SignedIn extends AuthState {
  const SignedIn(this.user);

  @override
  final AppUser user;
}
