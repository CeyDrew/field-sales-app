import 'package:field_sales/features/auth/data/pin_store.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PinMode { setup, unlock }

/// Sets the local PIN after login, or unlocks a locked session offline.
class PinScreen extends ConsumerStatefulWidget {
  const PinScreen({required this.mode, super.key});

  static const length = 4;

  final PinMode mode;

  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  final _controller = TextEditingController();
  String? _first;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onChanged(String value) async {
    if (value.length < PinScreen.length || _busy) return;
    final l10n = AppLocalizations.of(context);
    final session = ref.read(sessionControllerProvider.notifier);
    setState(() => _busy = true);
    _controller.clear();

    switch (widget.mode) {
      case PinMode.setup when _first == null:
        setState(() {
          _first = value;
          _error = null;
        });
      case PinMode.setup when _first == value:
        await session.setPin(value);
      case PinMode.setup:
        setState(() {
          _first = null;
          _error = l10n.pinMismatch;
        });
      case PinMode.unlock:
        final ok = await session.unlock(value);
        if (!ok && mounted) setState(() => _error = l10n.pinWrong);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(sessionControllerProvider).value;
    final remaining = switch (state) {
      Locked(:final failedAttempts) => PinStore.maxAttempts - failedAttempts,
      _ => PinStore.maxAttempts,
    };
    final title = switch ((widget.mode, _first)) {
      (PinMode.setup, null) => l10n.pinSetupTitle,
      (PinMode.setup, _) => l10n.pinConfirmTitle,
      (PinMode.unlock, _) => l10n.pinUnlockTitle(state?.user?.fullName ?? ''),
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                children: [
                  const Icon(Icons.lock_outline, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    key: const Key('pin.input'),
                    controller: _controller,
                    autofocus: true,
                    obscureText: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: PinScreen.length,
                    style: Theme.of(context).textTheme.headlineMedium,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      counterText: '',
                      labelText: l10n.pinLabel,
                    ),
                    onChanged: _onChanged,
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: 12),
                    Text(
                      widget.mode == PinMode.unlock
                          ? '$error ${l10n.pinAttemptsLeft(remaining)}'
                          : error,
                      key: const Key('pin.error'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  if (widget.mode == PinMode.unlock) ...[
                    const SizedBox(height: 24),
                    TextButton(
                      onPressed: () =>
                          ref.read(sessionControllerProvider.notifier).logout(),
                      child: Text(l10n.logout),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
