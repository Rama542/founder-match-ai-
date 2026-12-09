import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../data/messaging_providers.dart';
import 'chat_screen.dart';

class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key, this.selectedId});
  final String? selectedId;
  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final split = !context.isCompact;
    final list = _list(split);
    if (!split) {
      return Scaffold(
        appBar: AppBar(title: Text('Messages', style: AppTypography.pageTitle)),
        body: list,
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(
              width: context.isExpanded ? 380 : 320,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Messages', style: AppTypography.pageTitle),
                    ),
                  ),
                  Expanded(child: list),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: widget.selectedId == null
                  ? const AppEmptyState(
                      icon: Icons.forum_outlined,
                      title: 'Select a conversation',
                      message: 'Choose a match to continue your conversation.',
                    )
                  : ChatScreen(
                      key: ValueKey(widget.selectedId),
                      conversationId: widget.selectedId!,
                      embedded: true,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(bool split) {
    final v = ref.watch(conversationsProvider);
    final me = ref.watch(accountProvider)?.id;
    final online = ref.watch(connectivityProvider).value ?? true;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(conversationsProvider.future),
      child: AsyncView<List<ConversationSummary>>(
        value: v,
        onRetry: () => ref.invalidate(conversationsProvider),
        data: (all) {
          final q = _q.toLowerCase();
          final items = all
              .where(
                (c) =>
                    q.isEmpty ||
                    c.user.fullName.toLowerCase().contains(q) ||
                    (c.lastMessage?.body.toLowerCase().contains(q) ?? false),
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
            children: [
              if (!online)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: OfflineBanner(),
                ),
              AppSearchBar(
                hint: 'Search conversations',
                onChanged: (v) => setState(() => _q = v),
              ),
              const SizedBox(height: 12),
              if (all.isEmpty)
                const SizedBox(
                  height: 400,
                  child: AppEmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'No conversations yet',
                    message:
                        'When you match with someone, your conversation will appear here.',
                  ),
                )
              else
                for (final c in items)
                  _ConversationTile(
                    c: c,
                    me: me,
                    selected: c.id == widget.selectedId,
                    onTap: () => context.go('/messages/${c.id}'),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.c,
    required this.me,
    required this.selected,
    required this.onTap,
  });
  final ConversationSummary c;
  final String? me;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final last = c.lastMessage;
    final preview = last == null
        ? 'Say hello 👋'
        : (last.senderId == me ? 'You: ' : '') +
              (last.body.isNotEmpty
                  ? last.body
                  : (last.attachments.isNotEmpty ? '📎 Attachment' : ''));
    return Material(
      color: selected ? AppColors.lavender : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              AppAvatar(
                name: c.user.fullName,
                url: c.user.avatarUrl,
                size: 52,
                online: c.user.online,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.user.fullName,
                            style: AppTypography.bodyStrong,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          Fmt.relative(c.lastMessageAt),
                          style: AppTypography.caption.copyWith(
                            color: c.unreadCount > 0
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.secondary.copyWith(
                              color: c.unreadCount > 0
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                              fontWeight: c.unreadCount > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (c.unreadCount > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${c.unreadCount}',
                              style: AppTypography.caption.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
