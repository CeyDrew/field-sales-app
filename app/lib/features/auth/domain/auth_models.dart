import 'package:json_annotation/json_annotation.dart';

part 'auth_models.g.dart';

/// Roles the mobile app knows about. Server role names are Turkish constants.
enum AppRole {
  admin('Yonetici'),
  salesRep('SatisTemsilcisi'),
  driver('Surucu'),
  warehouse('DepoSorumlusu')
  ;

  const AppRole(this.serverName);

  final String serverName;

  static AppRole? fromServer(String name) =>
      values.where((r) => r.serverName == name).firstOrNull;
}

@JsonSerializable()
final class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.roles,
    this.salesRepresentativeId,
    this.driverId,
    this.canSeeFinancials = false,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) =>
      _$AppUserFromJson(json);

  final String id;
  final String email;
  final String fullName;
  final List<String> roles;
  final int? salesRepresentativeId;
  final int? driverId;
  final bool canSeeFinancials;

  Set<AppRole> get appRoles => roles.map(AppRole.fromServer).nonNulls.toSet();

  bool get isDriver => appRoles.contains(AppRole.driver);

  bool get isSalesRep =>
      appRoles.contains(AppRole.salesRep) || appRoles.contains(AppRole.admin);

  Map<String, dynamic> toJson() => _$AppUserToJson(this);
}

@JsonSerializable()
final class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.accessTokenExpiresAt,
    required this.refreshToken,
    required this.refreshTokenExpiresAt,
  });

  factory AuthTokens.fromJson(Map<String, dynamic> json) =>
      _$AuthTokensFromJson(json);

  final String accessToken;
  final DateTime accessTokenExpiresAt;
  final String refreshToken;
  final DateTime refreshTokenExpiresAt;

  /// Treats the access token as expired slightly early so a request never
  /// leaves with a token that dies in flight.
  bool accessExpiresSoon(DateTime now) => !now.isBefore(
    accessTokenExpiresAt.subtract(const Duration(seconds: 30)),
  );

  bool refreshExpired(DateTime now) => !now.isBefore(refreshTokenExpiresAt);

  Map<String, dynamic> toJson() => _$AuthTokensToJson(this);
}

/// The `/auth/login` and `/auth/refresh` response.
final class AuthSession {
  const AuthSession({required this.tokens, required this.user});

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    tokens: AuthTokens.fromJson(json),
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
  );

  final AuthTokens tokens;
  final AppUser user;
}
