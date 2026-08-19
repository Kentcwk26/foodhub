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
      appBar: AppBar(title: const Text('Ask FoodHub')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.isCompact ? 16 : 24,
                    16,
                    context.isCompact ? 16 : 24,
                    10,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: scheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Ask about the live FoodHub menu or orders from this QR session. The assistant is read-only and cannot submit, edit, confirm or cancel orders.',
                            style: TextStyle(
                              color: scheme.onSecondaryContainer,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: messages.isEmpty
                      ? _AskEmptyState(onSuggestion: _useSuggestion)
                      : ListView.builder(
                          controller: scrollController,
                          padding: EdgeInsets.symmetric(
                            horizontal: context.isCompact ? 16 : 24,
                            vertical: 12,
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
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.isCompact ? 12 : 24,
                    8,
                    context.isCompact ? 12 : 24,
                    12,
                  ),
                  child: Material(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    elevation: 2,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: question,
                              minLines: 1,
                              maxLines: 4,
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
                          IconButton.filled(
                            tooltip: 'Send',
                            onPressed: sending ? null : _send,
                            icon: const Icon(Icons.send),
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

class _AskEmptyState extends StatelessWidget {
  const _AskEmptyState({required this.onSuggestion});
  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const suggestions = [
      'What are some popular-looking options on the menu?',
      'What is the status of my order?',
      'Which menu items are available right now?',
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.auto_awesome,
                color: scheme.onPrimaryContainer,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'How can I help?',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'I can answer using the live FoodHub menu and your current QR-session orders.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            for (final suggestion in suggestions) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => onSuggestion(suggestion),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(suggestion),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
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
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: context.isCompact ? 310 : 650),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: user ? scheme.primary : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(user ? 18 : 5),
              bottomRight: Radius.circular(user ? 5 : 18),
            ),
          ),
          child: Text(
            text,
            style: TextStyle(
              color: user ? scheme.onPrimary : scheme.onSurface,
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const SizedBox(
        width: 36,
        height: 16,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    ),
  );
}
