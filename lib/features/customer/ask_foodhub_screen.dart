import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../providers/providers.dart';

class AskFoodHubScreen extends ConsumerStatefulWidget {
  const AskFoodHubScreen({super.key, required this.token});
  final String token;

  @override
  ConsumerState<AskFoodHubScreen> createState() => _AskFoodHubScreenState();
}

class _AskFoodHubScreenState extends ConsumerState<AskFoodHubScreen> {
  final question = TextEditingController();
  final scrollController = ScrollController();
  final List<({bool user, String text})> messages = [];
  bool sending = false;

  @override
  void dispose() {
    question.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text('Ask FoodHub')),
      body: SafeArea(
        top: false,
        child: Center(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 14 : 24,
                  12,
                  context.isCompact ? 14 : 24,
                  6,
                ),
                child: _AskNoticeCard(),
              ),
              Expanded(
                child: messages.isEmpty
                    ? _AskEmptyState(onSuggestion: _useSuggestion)
                    : ListView.builder(
                        controller: scrollController,
                        padding: EdgeInsets.fromLTRB(
                          context.isCompact ? 14 : 24,
                          14,
                          context.isCompact ? 14 : 24,
                          24,
                        ),
                        itemCount: messages.length + (sending ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == messages.length) {
                            return const _TypingBubble();
                          }
                          final message = messages[i];
                          return _ChatBubble(
                            user: message.user,
                            text: message.text,
                          );
                        },
                      ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                ),
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 12 : 24,
                  10,
                  context.isCompact ? 12 : 24,
                  12,
                ),
                child: Material(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(22),
                  elevation: 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: question,
                            minLines: 1,
                            maxLines: 5,
                            textInputAction: TextInputAction.send,
                            decoration: const InputDecoration(
                              hintText: 'Ask about the menu or your order…',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox.square(
                          dimension: 44,
                          child: IconButton.filled(
                            tooltip: 'Send',
                            onPressed: sending ? null : _send,
                            icon: const Icon(Icons.arrow_upward),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _useSuggestion(String value) {
    question.text = value;
    _send();
  }

  Future<void> _send() async {
    final text = question.text.trim();
    if (text.isEmpty || sending) return;

    setState(() {
      messages.add((user: true, text: text));
      question.clear();
      sending = true;
    });
    _scrollToBottom();

    try {
      final user = await ref
          .read(orderRepositoryProvider)
          .ensureAnonymousCustomer();
      final answer = await ref
          .read(foodHubAiServiceProvider)
          .ask(question: text, qrToken: widget.token, customerUid: user.uid);

      if (mounted) {
        setState(() => messages.add((user: false, text: answer)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        messages.add((user: false, text: _friendlyAiError(e)));
      });
    } finally {
      if (mounted) {
        setState(() => sending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  String _friendlyAiError(Object error) {
    final message = error.toString();

    if (message.contains('Ask FoodHub is temporarily busy')) {
      return 'Ask FoodHub is receiving a lot of requests right now. '
          'Please try again in a moment.';
    }

    if (message.contains('Ask FoodHub has reached its current usage limit')) {
      return 'Ask FoodHub is temporarily unavailable because its '
          'usage limit has been reached. Please try again later.';
    }

    return 'Sorry, Ask FoodHub could not answer that right now. '
        'Please try again.';
  }
}

class _AskNoticeCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.info_outline,
              size: 20,
              color: scheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Menu & order assistant',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Ask about the live FoodHub menu or orders from this QR session. '
                  'The assistant is read-only and cannot submit, edit, confirm or cancel orders.',
                  style: TextStyle(
                    color: scheme.onSecondaryContainer,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AskEmptyState extends StatelessWidget {
  const _AskEmptyState({required this.onSuggestion});
  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const suggestions = [
      (
        Icons.local_fire_department_outlined,
        'Popular choices',
        'What are some popular-looking options on the menu?',
      ),
      (
        Icons.receipt_long_outlined,
        'Track my order',
        'What is the status of my order?',
      ),
      (
        Icons.restaurant_menu_outlined,
        'Available now',
        'Which menu items are available right now?',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final cardWidth = wide
            ? (constraints.maxWidth - 32 - 16) / 3
            : double.infinity;

        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(context.isCompact ? 18 : 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(
                    Icons.auto_awesome,
                    color: scheme.onPrimaryContainer,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'How can I help?',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ask about dishes, availability, or your current table orders.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final suggestion in suggestions)
                      SizedBox(
                        width: cardWidth,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.all(14),
                            alignment: Alignment.centerLeft,
                          ),
                          onPressed: () => onSuggestion(suggestion.$3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(suggestion.$1, size: 20),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      suggestion.$2,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      suggestion.$3,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.user, required this.text});
  final bool user;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (user) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isCompact ? 300 : 560,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                child: SelectableText(
                  text,
                  style: TextStyle(color: scheme.onPrimary, height: 1.4),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ChatAvatar(
              icon: Icons.person_outline,
              background: scheme.primaryContainer,
              foreground: scheme.onPrimaryContainer,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ChatAvatar(
            icon: Icons.auto_awesome,
            background: scheme.secondaryContainer,
            foreground: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 720),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FoodHub Assistant',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _AssistantMessageBody(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatAvatar extends StatelessWidget {
  const _ChatAvatar({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: 18, color: foreground),
  );
}

class _AssistantMessageBody extends StatelessWidget {
  const _AssistantMessageBody({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final lines = text
        .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1')
        .split('\n');

    final widgets = <Widget>[];

    for (final rawLine in lines) {
      final line = rawLine.trim();

      if (line.isEmpty) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: 8));
        }
        continue;
      }

      final bulletMatch = RegExp(r'^[\-\*•]\s*(.+)$').firstMatch(line);

      if (bulletMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 7),
                  child: Icon(Icons.circle, size: 6),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: SelectableText(
                    bulletMatch.group(1)!,
                    style: const TextStyle(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: SelectableText(line, style: const TextStyle(height: 1.45)),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ChatAvatar(
            icon: Icons.auto_awesome,
            background: scheme.secondaryContainer,
            foreground: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 9),
                Text(
                  'FoodHub is thinking…',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
