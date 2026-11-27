import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const _demoAccounts = ['temsilci@erp.local', 'surucu@erp.local'];

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .login(_email.text, _password.text);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(
        () => _error = switch (failure) {
          UnauthorizedFailure() => l10n.loginInvalidCredentials,
          NetworkFailure() => l10n.loginOffline,
          _ => l10n.loginFailed,
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expired = switch (ref.watch(sessionControllerProvider).value) {
      SignedOut(:final expired) => expired,
      _ => false,
    };
    final isDev = ref.watch(appConfigProvider).flavor == AppFlavor.dev;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.local_shipping_outlined,
                        size: 56,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.appTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 32),
                      if (expired) ...[
                        _Banner(text: l10n.loginSessionExpired),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        key: const Key('login.email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(labelText: l10n.loginEmail),
                        validator: (v) => (v == null || !v.contains('@'))
                            ? l10n.loginEmailInvalid
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('login.password'),
                        controller: _password,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: l10n.loginPassword,
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? l10n.loginPasswordRequired
                            : null,
                      ),
                      if (_error case final error?) ...[
                        const SizedBox(height: 16),
                        Text(
                          error,
                          key: const Key('login.error'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('login.submit'),
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(l10n.loginSubmit),
                      ),
                      if (isDev) ...[
                        const SizedBox(height: 24),
                        Text(
                          l10n.loginDemoAccounts,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final email in _demoAccounts)
                              ActionChip(
                                label: Text(email),
                                onPressed: () {
                                  _email.text = email;
                                  _password.text = 'Demo123!';
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
      ),
    );
  }
}
