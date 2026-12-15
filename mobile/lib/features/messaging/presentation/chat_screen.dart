import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/utilities/format.dart';
import '../../../core/utilities/media.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../../matchmaking/presentation/safety_actions.dart';
import '../../meetings/presentation/schedule_meeting_sheet.dart';
import '../data/messaging_providers.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    this.embedded = false,
  });
  final String conversationId;
  final bool embedded;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _typing = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
        ref
            .read(chatControllerProvider(widget.conversationId).notifier)
            .loadMore();
      }
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    _setTyping(false);
    ref.read(chatControllerProvider(widget.conversationId).notifier).send(text);
  }

  void _setTyping(bool v) {
    if (v == _typing) return;
    _typing = v;
    ref.read(chatControllerProvider(widget.conversationId).notifier).typing(v);
  }

  Future<void> _attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.image_outlined,
                color: AppColors.primary,
              ),
              title: const Text('Photo'),
              onTap: () => Navigator.pop(c, 'image'),
            ),
            ListTile(
              leading: const Icon(
                Icons.picture_as_pdf_outlined,
                color: AppColors.primary,
              ),
              title: const Text('PDF / pitch deck'),
              onTap: () => Navigator.pop(c, 'pdf'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    final f = choice == 'image'
        ? await MediaPicker.image()
        : await MediaPicker.file();
    if (f == null) return;
    setState(() => _uploading = true);
    try {
      final up = await ref
          .read(apiClientProvider)
          .upload('chat', f.bytes, f.name);
      final att = Attachment({
        'id': up['id'],
        'uploadId': up['id'],
        'name': up['originalName'],
        'mimeType': up['mimeType'],
        'url': up['url'],
        'sizeBytes': up['sizeBytes'],
      });
      await ref
          .read(chatControllerProvider(widget.conversationId).notifier)
          .send(_input.text.trim(), attachments: [att]);
      _input.clear();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _search() async {
    final q = TextEditingController();
    List<ChatMessage> results = [];
    await AppBottomSheet.show(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: TextField(
                  controller: q,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Search messages',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onSubmitted: (v) async {
                    if (v.trim().isEmpty) return;
                    final r = await ref
                        .read(apiClientProvider)
                        .get<List<dynamic>>(
                          '/conversations/${widget.conversationId}/search',
                          query: {'q': v.trim()},
                        );
                    set(
                      () => results = r
                          .map((e) => ChatMessage.fromJson(e as Json))
                          .toList(),
                    );
                  },
                ),
              ),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Text(
                          'No results',
                          style: AppTypography.secondary,
                        ),
                      )
                    : ListView(
                        children: [
                          for (final m in results)
                            ListTile(
                              title: Text(m.body),
                              subtitle: Text(Fmt.dateTime(m.createdAt)),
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

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(chatControllerProvider(widget.conversationId));
    final notFound =
        st.error != null &&
        st.messages.isEmpty &&
        ApiException.from(st.error!).isNotFound;
    final conv = ref
        .watch(conversationsProvider)
        .value
        ?.where((c) => c.id == widget.conversationId)
        .firstOrNull;
    final me = ref.watch(accountProvider)!.id;
    final other = conv?.user;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        automaticallyImplyLeading: !widget.embedded,
        titleSpacing: widget.embedded ? 20 : 0,
        shape: const Border(bottom: BorderSide(color: AppColors.border)),
        title: other == null
            ? const Text('Chat')
            : InkWell(
                onTap: () => context.push('/profile/${other.id}'),
                child: Row(
                  children: [
                    AppAvatar(
                      name: other.fullName,
                      url: other.avatarUrl,
                      size: 40,
                      online: other.online,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            other.fullName,
                            style: AppTypography.bodyStrong,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            st.otherTyping
                                ? 'typing…'
                                : (other.online == true
                                      ? 'Online'
                                      : other.subtitle),
                            style: AppTypography.caption.copyWith(
                              color: st.otherTyping || other.online == true
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        actions: [
          IconButton(
            tooltip: 'Search messages',
            icon: const Icon(Icons.search_rounded),
            onPressed: _search,
          ),
          if (other != null)
            IconButton(
              tooltip: 'Schedule meeting',
              icon: const Icon(
                Icons.event_available_rounded,
                color: AppColors.primary,
              ),
              onPressed: () => ScheduleMeetingSheet.show(
                context,
                inviteeId: other.id,
                inviteeName: other.fullName,
              ),
            ),
          if (other != null)
            PopupMenuButton<String>(
              tooltip: 'Conversation options',
              onSelected: (v) async {
                if (v == 'report') {
                  return SafetyActions.report(
                    context,
                    ref,
                    targetType: 'USER',
                    targetId: other.id,
                  );
                }
                if (v == 'block' &&
                    await SafetyActions.block(
                      context,
                      ref,
                      userId: other.id,
                      name: other.fullName,
                    ) &&
                    context.mounted) {
                  ref.invalidate(conversationsProvider);
                  context.go('/messages');
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('Report')),
                PopupMenuItem(value: 'block', child: Text('Block')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: st.loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: AppLoadingSkeleton(count: 6, height: 44, radius: 18),
                  )
                : st.error != null && st.messages.isEmpty
                ? AppErrorState(
                    error: st.error!,
                    onRetry: () => ref
                        .read(
                          chatControllerProvider(
                            widget.conversationId,
                          ).notifier,
                        )
                        .load(),
                  )
                : st.messages.isEmpty
                ? AppEmptyState(
                    icon: Icons.waving_hand_outlined,
                    title: 'Start the conversation',
                    message: 'Introduce yourself and what you’re looking for.',
                  )
                : ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: st.messages.length + (st.otherTyping ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (st.otherTyping && i == 0) {
                        return const _TypingBubble();
                      }
                      final idx = st.otherTyping ? i - 1 : i;
                      final m = st.messages[idx];
                      final older = idx + 1 < st.messages.length
                          ? st.messages[idx + 1]
                          : null;
                      final showDate =
                          older == null ||
                          !DateUtils.isSameDay(older.createdAt, m.createdAt);
                      return Column(
                        children: [
                          if (showDate) _DateSeparator(m.createdAt),
                          _Bubble(
                            m: m,
                            mine: m.senderId == me,
                            onRetry: () => ref
                                .read(
                                  chatControllerProvider(
                                    widget.conversationId,
                                  ).notifier,
                                )
                                .retry(m),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          if (notFound)
            const SizedBox.shrink()
          else if (!st.matchActive)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: AppColors.incoming,
              child: Text(
                'This conversation is no longer active.',
                style: AppTypography.secondary,
                textAlign: TextAlign.center,
              ),
            )
          else
            _Composer(
              controller: _input,
              uploading: _uploading,
              onSend: _send,
              onAttach: _attach,
              onChanged: (v) => _setTyping(v.isNotEmpty),
            ),
        ],
      ),
    );
  }
}

class _DateSeparator extends StatelessWidget {
  const _DateSeparator(this.date);
  final DateTime date;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.lavender,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          Fmt.dayLabel(date),
          style: AppTypography.caption.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.mine, required this.onRetry});
  final ChatMessage m;
  final bool mine;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(mine ? 20 : 6),
      bottomRight: Radius.circular(mine ? 6 : 20),
    );
    Widget status() {
      if (!mine) return const SizedBox.shrink();
      return switch (m.sendState) {
        SendState.sending => const Icon(
          Icons.schedule_rounded,
          size: 14,
          color: AppColors.textSecondary,
          semanticLabel: 'Sending',
        ),
        SendState.failed => const Icon(
          Icons.error_outline_rounded,
          size: 14,
          color: AppColors.error,
          semanticLabel: 'Failed',
        ),
        SendState.sent => Icon(
          m.readAt != null || m.deliveredAt != null
              ? Icons.done_all_rounded
              : Icons.done_rounded,
          size: 15,
          color: m.readAt != null ? AppColors.primary : AppColors.textSecondary,
          semanticLabel: m.readAt != null
              ? 'Read'
              : m.deliveredAt != null
              ? 'Delivered'
              : 'Sent',
        ),
      };
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75 > 520
              ? 520
              : MediaQuery.sizeOf(context).width * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: mine ? AppColors.lavender : AppColors.incoming,
                  borderRadius: radius,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final a in m.attachments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: a.isImage
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 220,
                                  ),
                                  child: AppNetworkImage(url: a.url),
                                ),
                              )
                            : InkWell(
                                onTap: () => launchUrl(
                                  Uri.parse(AppConfig.resolveUrl(a.url)),
                                  mode: LaunchMode.externalApplication,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      color: AppColors.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        a.name,
                                        style: AppTypography.bodyStrong
                                            .copyWith(fontSize: 14),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      Fmt.fileSize(a.sizeBytes),
                                      style: AppTypography.caption,
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    if (m.body.isNotEmpty)
                      SelectableText(
                        m.body,
                        style: AppTypography.body.copyWith(fontSize: 15),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    Fmt.time(m.createdAt),
                    style: AppTypography.caption.copyWith(fontSize: 11),
                  ),
                  const SizedBox(width: 4),
                  status(),
                  if (m.sendState == SendState.failed)
                    TextButton(
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 32),
                      ),
                      child: const Text('Retry'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();
  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.incoming,
        borderRadius: BorderRadius.circular(20),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: AppColors.textSecondary.withValues(
                    alpha:
                        0.3 + 0.7 * (((_c.value * 3) - i).abs() < 0.5 ? 1 : 0),
                  ),
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.uploading,
    required this.onSend,
    required this.onAttach,
    required this.onChanged,
  });
  final TextEditingController controller;
  final bool uploading;
  final VoidCallback onSend, onAttach;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Attach file',
              onPressed: uploading ? null : onAttach,
              icon: uploading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.add_circle_outline_rounded,
                      color: AppColors.primary,
                    ),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'Write a message…',
                  filled: true,
                  fillColor: AppColors.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppColors.secondary),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, v, _) => AnimatedScale(
                scale: v.text.trim().isEmpty ? 0.85 : 1,
                duration: AppDurations.fast,
                child: Material(
                  color: Colors.transparent,
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: primaryGradient,
                      shape: BoxShape.circle,
                      boxShadow: v.text.trim().isEmpty ? null : AppShadows.glow,
                    ),
                    child: IconButton(
                      tooltip: 'Send',
                      onPressed: v.text.trim().isEmpty ? null : onSend,
                      icon: const Icon(Icons.send_rounded, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
