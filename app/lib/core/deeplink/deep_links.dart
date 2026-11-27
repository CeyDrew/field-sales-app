import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';

/// `fieldsales://orders/123` → `/orders/123`.
///
/// The custom scheme puts the first segment in the host, and Flutter's
/// built-in deep linking passes only the path to the router, which would
/// lose it. So the platform hand-off is disabled and links arrive here whole.
String? routeForDeepLink(Uri uri) {
  if (uri.scheme != 'fieldsales' || uri.host.isEmpty) return null;
  final path = '/${uri.host}${uri.path}';
  return uri.hasQuery ? '$path?${uri.query}' : path;
}

/// Forwards incoming links, including the one that launched the app.
StreamSubscription<Uri> listenForDeepLinks(GoRouter router, {AppLinks? links}) {
  return (links ?? AppLinks()).uriLinkStream.listen((uri) {
    if (routeForDeepLink(uri) case final route?) router.go(route);
  });
}
