import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/preferences/preferences.dart';
import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/core/theme/app_theme.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FieldSalesApp extends ConsumerStatefulWidget {
  const FieldSalesApp({super.key});

  /// Time in background after which the session locks.
  static const lockAfter = Duration(minutes: 5);

  @override
  ConsumerState<FieldSalesApp> createState() => _FieldSalesAppState();
}

class _FieldSalesAppState extends ConsumerState<FieldSalesApp> {
  late final AppLifecycleListener _lifecycle;
  DateTime? _hiddenAt;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _hiddenAt = ref.read(clockProvider)(),
      onShow: _lockIfAwayTooLong,
    );
  }

  void _lockIfAwayTooLong() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt == null) return;
    final away = ref.read(clockProvider)().difference(hiddenAt);
    if (away >= FieldSalesApp.lockAfter) {
      ref.read(sessionControllerProvider.notifier).lock();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final prefs = ref.watch(preferencesControllerProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: prefs.themeMode,
      locale: prefs.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
    );
  }
}
