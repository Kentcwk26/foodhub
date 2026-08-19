import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../providers/providers.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  String pin = '';
  bool busy = false;
  String? error;
  String? success;

  Future<void> submit() async {
    if (pin.length != 4 || busy) return;

    setState(() {
      busy = true;
      error = null;
      success = null;
    });

    try {
      final auth = ref.read(firebaseAuthProvider);

      if (auth.currentUser != null) {
        await auth.signOut();
      }

      final repo = ref.read(staffRepositoryProvider);

      await repo.seedDefaultsIfEmpty();

      final staff = await repo.loginWithPin(pin);

      if (!mounted) return;

      if (staff == null) {
        setState(() {
          pin = '';
          error = 'PIN not found or staff member is inactive.';
          success = null;
          busy = false;
        });
        return;
      }

      setState(() {
        error = null;
        success = 'Welcome ${staff.name}! Sign in successful.';
      });

      await Future<void>.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      ref.read(staffSessionProvider.notifier).login(staff);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        pin = '';
        success = null;
        error = '$e';
        busy = false;
      });
    }
  }

  void digit(String value) {
    if (busy || pin.length >= 4) return;

    setState(() {
      pin += value;
      error = null;
      success = null;
    });

    if (pin.length == 4) {
      submit();
    }
  }

  void backspace() {
    if (busy || pin.isEmpty) return;

    setState(() {
      pin = pin.substring(0, pin.length - 1);
      error = null;
      success = null;
    });
  }

  void clearPin() {
    if (busy || pin.isEmpty) return;

    setState(() {
      pin = '';
      error = null;
      success = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pagePadding = context.pagePadding;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewportConstraints) {
            final availableHeight =
                (viewportConstraints.maxHeight - pagePadding.vertical)
                    .clamp(0.0, double.infinity)
                    .toDouble();

            return SingleChildScrollView(
              padding: pagePadding,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: availableHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 760;

                          final form = _LoginForm(
                            pin: pin,
                            busy: busy,
                            error: error,
                            success: success,
                            onDigit: digit,
                            onBackspace: backspace,
                            onClear: clearPin,
                          );

                          if (!wide) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                28,
                                24,
                                24,
                              ),
                              child: form,
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 560,
                                  ),
                                  padding: const EdgeInsets.all(40),
                                  color: scheme.primaryContainer,
                                  child: _DesktopLoginIntroduction(
                                    scheme: scheme,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 420,
                                child: Padding(
                                  padding: const EdgeInsets.all(36),
                                  child: form,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DesktopLoginIntroduction extends StatelessWidget {
  const _DesktopLoginIntroduction({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(Icons.local_dining, color: scheme.onPrimary, size: 30),
        ),
        const SizedBox(height: 24),
        Text(
          'FoodHub POS',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Restaurant operations, kitchen fulfilment and QR ordering '
          'in one workspace.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: scheme.onPrimaryContainer,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 32),
        const _FeatureLine(
          icon: Icons.table_restaurant_outlined,
          text: 'Tables and live orders',
        ),
        const SizedBox(height: 14),
        const _FeatureLine(
          icon: Icons.soup_kitchen_outlined,
          text: 'Kitchen and serving workflow',
        ),
        const SizedBox(height: 14),
        const _FeatureLine(
          icon: Icons.receipt_long_outlined,
          text: 'Payments and transaction history',
        ),
        const SizedBox(height: 14),
        const _FeatureLine(
          icon: Icons.qr_code_2_outlined,
          text: 'Customer QR ordering',
        ),
      ],
    );
  }
}

class _LoginForm extends StatelessWidget {
  const _LoginForm({
    required this.pin,
    required this.busy,
    required this.error,
    required this.success,
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
  });

  final String pin;
  final bool busy;
  final String? error;
  final String? success;

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final year = DateTime.now().year;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LoginHeader(scheme: scheme),
        const SizedBox(height: 28),

        _PinIndicator(pinLength: pin.length),

        if (success != null) ...[
          const SizedBox(height: 20),
          _LoginSuccess(message: success!),
        ],

        if (error != null) ...[
          const SizedBox(height: 20),
          _LoginError(message: error!),
        ],

        const SizedBox(height: 26),

        _buildKeypad(context),

        if (busy && success == null) ...[
          const SizedBox(height: 18),
          const LinearProgressIndicator(),
        ],

        const SizedBox(height: 22),

        Text(
          '$year FoodHub POS. All rights reserved.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildKeypad(BuildContext context) {
    return Column(
      children: [
        _keypadRow(context, [
          _numberKey(context, '1'),
          _numberKey(context, '2'),
          _numberKey(context, '3'),
        ]),
        const SizedBox(height: 10),
        _keypadRow(context, [
          _numberKey(context, '4'),
          _numberKey(context, '5'),
          _numberKey(context, '6'),
        ]),
        const SizedBox(height: 10),
        _keypadRow(context, [
          _numberKey(context, '7'),
          _numberKey(context, '8'),
          _numberKey(context, '9'),
        ]),
        const SizedBox(height: 10),
        _keypadRow(context, [
          _iconKey(
            context,
            icon: Icons.backspace_outlined,
            onPressed: busy || pin.isEmpty ? null : onBackspace,
            tooltip: 'Backspace',
          ),
          _numberKey(context, '0'),
          _iconKey(
            context,
            icon: Icons.clear,
            onPressed: busy || pin.isEmpty ? null : onClear,
            tooltip: 'Clear',
          ),
        ]),
      ],
    );
  }

  Widget _keypadRow(BuildContext context, List<Widget> keys) {
    return Row(
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: context.isCompact ? 58 : 64,
              child: keys[i],
            ),
          ),
        ],
      ],
    );
  }

  Widget _numberKey(BuildContext context, String value) {
    return FilledButton.tonal(
      onPressed: busy
          ? null
          : () {
              onDigit(value);
            },
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Text(
        value,
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _iconKey(
    BuildContext context, {
    required IconData icon,
    required VoidCallback? onPressed,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Icon(icon, size: 22),
      ),
    );
  }
}

class _LoginHeader extends StatelessWidget {
  const _LoginHeader({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (context.isCompact) ...[
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.local_dining, color: scheme.onPrimary, size: 24),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Staff sign in',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Enter your 4-digit staff PIN',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PinIndicator extends StatelessWidget {
  const _PinIndicator({required this.pinLength});

  final int pinLength;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      label: '$pinLength of 4 PIN digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(4, (index) {
          final filled = index < pinLength;

          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            width: filled ? 19 : 16,
            height: filled ? 19 : 16,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? scheme.primary : Colors.transparent,
              border: Border.all(
                color: filled ? scheme.primary : scheme.outlineVariant,
                width: 1.6,
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _LoginSuccess extends StatelessWidget {
  const _LoginSuccess({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_rounded,
                color: scheme.onPrimary,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoginError extends StatelessWidget {
  const _LoginError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  const _FeatureLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.onPrimaryContainer;

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: color, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
