import 'package:flutter/material.dart';

class CustomerQrUnavailableScreen extends StatelessWidget {
  const CustomerQrUnavailableScreen({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    this.onRetry,
  });

  const CustomerQrUnavailableScreen.malformed({super.key})
    : title = 'This QR code is not valid',
      message =
          'The ordering link is incomplete or malformed. Please scan the QR code shown by restaurant staff again.',
      icon = Icons.qr_code_scanner_outlined,
      onRetry = null;

  const CustomerQrUnavailableScreen.expired({super.key, this.onRetry})
    : title = 'This QR code is no longer available',
      message =
          'This ordering session may have expired, been closed, or the QR code is no longer recognized. Please ask a staff member to start a new QR session.',
      icon = Icons.timer_off_outlined;

  const CustomerQrUnavailableScreen.closed({super.key})
    : title = 'Ordering session ended',
      message =
          'Ordering for this table has been closed. Please ask a staff member for a new QR code if you still want to order.',
      icon = Icons.qr_code_2_outlined,
      onRetry = null;

  final String title;
  final String message;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('FoodHub')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Icon(
                          icon,
                          size: 38,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 20,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'You do not need to enter a table number manually. A new QR code will reconnect you to the correct table.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (onRetry != null) ...[
                        const SizedBox(height: 18),
                        FilledButton.tonalIcon(
                          onPressed: onRetry,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try again'),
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
