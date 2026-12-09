import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../../matchmaking/presentation/safety_actions.dart';
import '../data/feed_controller.dart';
import 'create_post_sheet.dart';

const postCategories = {
  'GENERAL': 'Update',
  'STARTUP_UPDATE': 'Startup update',
  'MILESTONE': 'Milestone',
  'FUNDING': 'Funding',
  'PRODUCT_LAUNCH': 'Product launch',
  'INSIGHT': 'Insight',
};

class PostCard extends ConsumerWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.feed,
    this.onOpen,
  });
  final Post post;
  final String feed;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = post;
    final ctrl = ref.read(feedControllerProvider(feed).notifier);
    Future<void> guard(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        if (context.mounted) AppSnackbar.error(context, e);
      }
    }

    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => context.push('/profile/${p.author.id}'),
                child: AppAvatar(
                  name: p.author.fullName,
                  url: p.author.avatarUrl,
                  size: 44,
                  ring: p.author.role == UserRole.investor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.author.fullName,
                            style: AppTypography.bodyStrong,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (p.isDemo)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: DemoBadge(),
                          ),
                      ],
                    ),
                    Text(
                      '${p.author.headline ?? p.author.role?.label ?? ''} · ${Fmt.relative(p.createdAt)}${p.edited ? ' · edited' : ''}',
                      style: AppTypography.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Post options',
                onSelected: (v) async {
                  switch (v) {
                    case 'edit':
                      final updated = await CreatePostSheet.show(
                        context,
                        editing: p,
                      );
                      if (updated != null) ctrl.upsert(updated);
                    case 'delete':
                      if (await AppDialog.confirm(
                        context,
                        title: 'Delete post?',
                        message: 'This cannot be undone.',
                        confirmLabel: 'Delete',
                        destructive: true,
                      )) {
                        await guard(() => ctrl.delete(p));
                      }
                    case 'report':
                      await SafetyActions.report(
                        context,
                        ref,
                        targetType: 'POST',
                        targetId: p.id,
                      );
                    case 'block':
                      if (await SafetyActions.block(
                        context,
                        ref,
                        userId: p.author.id,
                        name: p.author.fullName,
                      )) {
                        ctrl.refresh();
                      }
                  }
                },
                itemBuilder: (_) => p.isMine
                    ? const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ]
                    : const [
                        PopupMenuItem(
                          value: 'report',
                          child: Text('Report post'),
                        ),
                        PopupMenuItem(
                          value: 'block',
                          child: Text('Block author'),
                        ),
                      ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (p.category != 'GENERAL')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppBadge(
                label: postCategories[p.category] ?? p.category,
                dense: true,
                icon: p.category == 'FUNDING'
                    ? Icons.payments_outlined
                    : Icons.campaign_outlined,
              ),
            ),
          Text(p.body, style: AppTypography.body),
          if (p.mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: p.mediaUrls.length == 1
                  ? AspectRatio(
                      aspectRatio: 16 / 10,
                      child: AppNetworkImage(url: p.mediaUrls.first),
                    )
                  : SizedBox(
                      height: 200,
                      child: Row(
                        children: [
                          for (
                            var i = 0;
                            i < p.mediaUrls.length.clamp(0, 3);
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(width: 4),
                            Expanded(
                              child: SizedBox.expand(
                                child: AppNetworkImage(url: p.mediaUrls[i]),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
          if (p.poll != null)
            _Poll(post: p, onVote: (id) => guard(() => ctrl.vote(p, id))),
          const SizedBox(height: 6),
          Row(
            children: [
              _Action(
                icon: p.likedByMe
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: p.likedByMe
                    ? AppColors.primary
                    : AppColors.textSecondary,
                label: '${p.likeCount}',
                tooltip: p.likedByMe ? 'Unlike' : 'Like',
                onTap: () => guard(() => ctrl.toggleLike(p)),
              ),
              _Action(
                icon: Icons.mode_comment_outlined,
                label: '${p.commentCount}',
                tooltip: 'Comments',
                onTap: onOpen ?? () => context.push('/community/posts/${p.id}'),
              ),
              _Action(
                icon: Icons.ios_share_rounded,
                tooltip: 'Share',
                onTap: () => SharePlus.instance.share(
                  ShareParams(
                    text:
                        '${p.author.fullName} on FounderMatch AI:\n\n${p.body}',
                  ),
                ),
              ),
              const Spacer(),
              _Action(
                icon: p.bookmarkedByMe
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: p.bookmarkedByMe
                    ? AppColors.primary
                    : AppColors.textSecondary,
                tooltip: p.bookmarkedByMe ? 'Remove bookmark' : 'Bookmark',
                onTap: () => guard(() => ctrl.toggleBookmark(p)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.label,
    this.color = AppColors.textSecondary,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final String? label;
  final Color color;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: color),
              if (label != null) ...[
                const SizedBox(width: 6),
                Text(
                  label!,
                  style: AppTypography.caption.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _Poll extends StatelessWidget {
  const _Poll({required this.post, required this.onVote});
  final Post post;
  final ValueChanged<String> onVote;
  @override
  Widget build(BuildContext context) {
    final poll = post.poll!;
    final options = (poll['options'] as List).cast<Json>();
    final total = poll['totalVotes'] as int? ?? 0;
    final mine = poll['myVote'] as String?;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onVote(o['id'] as String),
                child: Stack(
                  children: [
                    Container(
                      height: 46,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: mine == o['id']
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                    ),
                    if (mine != null)
                      FractionallySizedBox(
                        widthFactor: total == 0
                            ? 0
                            : (o['votes'] as int) / total,
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.lavender,
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    SizedBox(
                      height: 46,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                o['label'] as String,
                                style: AppTypography.secondary.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: mine == o['id']
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (mine != null)
                              Text(
                                '${total == 0 ? 0 : ((o['votes'] as int) * 100 / total).round()}%',
                                style: AppTypography.caption,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '$total vote${total == 1 ? '' : 's'}',
              style: AppTypography.caption,
            ),
          ),
        ],
      ),
    );
  }
}
