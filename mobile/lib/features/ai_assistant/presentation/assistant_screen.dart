import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/logo.dart';
import '../../../shared/models/models.dart';

final aiStatusProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(apiClientProvider).get<Json>('/ai/status'),
);
final aiConversationsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) async =>
      (await ref
              .watch(apiClientProvider)
              .get<List<dynamic>>('/ai/conversations'))
          .cast<Json>(),
);

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});
  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String? _conversationId;
  final List<Json> _messages = [];
  bool _thinking = false;
  bool _includeStartup = false;
  String? _error;

  static const _suggestions = [
    'Write a 30-second elevator pitch for my startup',
    'What questions will seed investors ask me?',
    'Review my business model for weaknesses',
    'Draft a fundraising email to an angel investor',
    'Suggest customer validation experiments',
    'Explain my latest assessment results',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(String id) async {
    final c = await ref
        .read(apiClientProvider)
        .get<Json>('/ai/conversations/$id');
    setState(() {
      _conversationId = id;
      _messages
        ..clear()
        ..addAll((c['messages'] as List).cast<Json>());
      _error = null;
    });
  }

  void _new() => setState(() {
    _conversationId = null;
    _messages.clear();
    _error = null;
  });

  Future<bool> _ensureConsent() async {
    final acc = ref.read(accountProvider)!;
    if (acc.aiProcessingConsent) return true;
    final ok = await AppDialog.confirm(
      context,
      title: 'Share startup data with the AI provider?',
      message:
          'To personalise answers, your startup profile, metrics and latest assessment summary will be sent to the configured external AI provider. You can revoke this anytime in Settings → Privacy.',
      confirmLabel: 'Allow',
    );
    if (!ok) return false;
    final r = await ref
        .read(apiClientProvider)
        .patch<Json>('/profiles/me', data: {'aiProcessingConsent': true});
    ref
        .read(sessionProvider.notifier)
        .setAccount(Account.fromJson(r['account'] as Json));
    return true;
  }

  Future<void> _send([String? text]) async {
    final msg = (text ?? _input.text).trim();
    if (msg.isEmpty || _thinking) return;
    _input.clear();
    setState(() {
      _messages.add({
        'role': 'user',
        'content': msg,
        'createdAt': DateTime.now().toIso8601String(),
      });
      _thinking = true;
      _error = null;
    });
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Json>(
            '/ai/pitch-assistant',
            data: {
              'message': msg,
              'conversationId': ?_conversationId,
              'includeStartupContext': _includeStartup,
            },
          );
      setState(() {
        _conversationId = r['conversationId'] as String;
        _messages.add(r['reply'] as Json);
      });
      ref.invalidate(aiConversationsProvider);
    } catch (e) {
      setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  Future<void> _regenerate() async {
    if (_conversationId == null) return;
    setState(() {
      if (_messages.isNotEmpty && _messages.last['role'] == 'assistant') {
        _messages.removeLast();
      }
      _thinking = true;
      _error = null;
    });
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Json>(
            '/ai/conversations/$_conversationId/regenerate',
            data: {'includeStartupContext': _includeStartup},
          );
      setState(() => _messages.add(r['reply'] as Json));
    } catch (e) {
      setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  Future<void> _clearAll() async {
    if (!await AppDialog.confirm(
      context,
      title: 'Clear all conversations?',
      message: 'Your assistant history will be permanently deleted.',
      confirmLabel: 'Clear',
      destructive: true,
    )) {
      return;
    }
    await ref.read(apiClientProvider).delete<dynamic>('/ai/conversations');
    ref.invalidate(aiConversationsProvider);
    _new();
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(aiStatusProvider);
    final history = _HistoryList(
      selected: _conversationId,
      onOpen: _open,
      onNew: _new,
      onClear: _clearAll,
    );
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('AI Pitch Assistant'),
        actions: [
          IconButton(
            tooltip: 'New conversation',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: _new,
          ),
          if (!context.isExpanded)
            Builder(
              builder: (c) => IconButton(
                tooltip: 'Conversation history',
                icon: const Icon(Icons.history_rounded),
                onPressed: () => Scaffold.of(c).openEndDrawer(),
              ),
            ),
        ],
      ),
      endDrawer: context.isExpanded
          ? null
          : Drawer(child: SafeArea(child: history)),
      body: status.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => AppErrorState(
          error: e,
          onRetry: () => ref.invalidate(aiStatusProvider),
        ),
        data: (s) {
          if (s['assistantConfigured'] != true) {
            return AppEmptyState(
              icon: Icons.settings_suggest_outlined,
              title: 'Configuration required',
              message: s['available'] == true
                  ? 'The AI pitch assistant needs an AI provider key (OpenAI, Gemini or Anthropic) configured on the server. No simulated answers are shown.'
                  : 'The AI service is not reachable right now. Please try again later.',
              actionLabel: 'Check again',
              onAction: () => ref.invalidate(aiStatusProvider),
            );
          }
          final chat = _chat(s['assistantProvider'] as String?);
          return context.isExpanded
              ? Row(
                  children: [
                    SizedBox(width: 300, child: history),
                    const VerticalDivider(width: 1),
                    Expanded(child: chat),
                  ],
                )
              : chat;
        },
      ),
    );
  }

  Widget _chat(String? provider) {
    final isFounder = ref.watch(accountProvider)?.role == UserRole.founder;
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 24),
                    const Center(child: FounderMatchMark(size: 64)),
                    const SizedBox(height: 16),
                    Text(
                      'How can I help with your startup today?',
                      style: AppTypography.section,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Answers are generated by $provider. Always validate important decisions.',
                      style: AppTypography.caption,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final s in _suggestions)
                          ActionChip(
                            label: Text(s),
                            onPressed: () => _send(s),
                            backgroundColor: AppColors.lavender,
                            side: BorderSide.none,
                          ),
                      ],
                    ),
                  ],
                )
              : ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount:
                      _messages.length +
                      (_thinking ? 1 : 0) +
                      (_error != null ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (_error != null && i == 0) {
                      return _ErrorBubble(
                        message: _error!,
                        onRetry: _regenerate,
                      );
                    }
                    final offset = _error != null ? 1 : 0;
                    if (_thinking && i == offset) {
                      return const _ThinkingBubble();
                    }
                    final idx =
                        _messages.length -
                        1 -
                        (i - offset - (_thinking ? 1 : 0));
                    final m = _messages[idx];
                    return _AiBubble(
                      m: m,
                      isLast: idx == _messages.length - 1,
                      onRegenerate: _regenerate,
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isFounder)
                  Row(
                    children: [
                      Switch(
                        value: _includeStartup,
                        onChanged: (v) async {
                          if (v && !await _ensureConsent()) return;
                          setState(() => _includeStartup = v);
                        },
                      ),
                      Expanded(
                        child: Text(
                          'Include my startup profile as context',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 4000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText:
                              'Ask about your pitch, market, fundraising…',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Ink(
                      decoration: const BoxDecoration(
                        gradient: primaryGradient,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        tooltip: 'Send',
                        onPressed: _thinking ? null : _send,
                        icon: const Icon(
                          Icons.arrow_upward_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AiBubble extends StatelessWidget {
  const _AiBubble({
    required this.m,
    required this.isLast,
    required this.onRegenerate,
  });
  final Json m;
  final bool isLast;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final user = m['role'] == 'user';
    final text = m['content'] as String;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: user
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!user) ...[
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                gradient: primaryGradient,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: user
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: user ? AppColors.lavender : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: user ? null : Border.all(color: AppColors.border),
                    ),
                    child: SelectableText(
                      text,
                      style: AppTypography.body.copyWith(fontSize: 15),
                    ),
                  ),
                  if (!user)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Copy',
                          iconSize: 18,
                          icon: const Icon(
                            Icons.copy_rounded,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: text));
                            AppSnackbar.show(context, 'Copied to clipboard');
                          },
                        ),
                        if (isLast)
                          IconButton(
                            tooltip: 'Regenerate',
                            iconSize: 18,
                            icon: const Icon(
                              Icons.refresh_rounded,
                              color: AppColors.textSecondary,
                            ),
                            onPressed: onRegenerate,
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(
            gradient: primaryGradient,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.auto_awesome_rounded,
            color: Colors.white,
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text('Thinking…', style: AppTypography.secondary),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ErrorBubble extends StatelessWidget {
  const _ErrorBubble({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 6),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.errorSoft,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, color: AppColors.error),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: AppTypography.secondary.copyWith(color: AppColors.error),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _HistoryList extends ConsumerWidget {
  const _HistoryList({
    required this.selected,
    required this.onOpen,
    required this.onNew,
    required this.onClear,
  });
  final String? selected;
  final ValueChanged<String> onOpen;
  final VoidCallback onNew, onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(aiConversationsProvider);
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.add_rounded, color: AppColors.primary),
          title: const Text('New conversation'),
          onTap: onNew,
        ),
        const Divider(),
        Expanded(
          child: list.when(
            data: (l) => l.isEmpty
                ? Center(
                    child: Text(
                      'No conversations yet',
                      style: AppTypography.secondary,
                    ),
                  )
                : ListView(
                    children: [
                      for (final c in l)
                        ListTile(
                          selected: c['id'] == selected,
                          selectedTileColor: AppColors.lavender,
                          title: Text(
                            c['title'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            Fmt.relative(
                              DateTime.parse(
                                c['updatedAt'] as String,
                              ).toLocal(),
                            ),
                          ),
                          onTap: () {
                            onOpen(c['id'] as String);
                            if (Scaffold.maybeOf(context)?.isEndDrawerOpen ??
                                false) {
                              Navigator.pop(context);
                            }
                          },
                          trailing: IconButton(
                            tooltip: 'Delete conversation',
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              await ref
                                  .read(apiClientProvider)
                                  .delete<dynamic>(
                                    '/ai/conversations/${c['id']}',
                                  );
                              ref.invalidate(aiConversationsProvider);
                              if (c['id'] == selected) onNew();
                            },
                          ),
                        ),
                    ],
                  ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => AppErrorState(error: e),
          ),
        ),
        TextButton.icon(
          onPressed: onClear,
          icon: const Icon(Icons.delete_sweep_outlined),
          label: const Text('Clear all'),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
