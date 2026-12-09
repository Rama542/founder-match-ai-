import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../data/feed_controller.dart';
import 'create_post_sheet.dart';
import 'post_card.dart';

class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key});
  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> {
  String _feed = 'for_you';
  final _scroll = ScrollController();

  static const _feeds = {
    'for_you': 'For You',
    'following': 'Following',
    'startups': 'Startups',
    'investors': 'Investors',
    'funding': 'Funding',
    'launches': 'Product Launches',
    'insights': 'Startup Insights',
    'bookmarks': 'Saved',
  };

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
        ref.read(feedControllerProvider(_feed).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final p = await CreatePostSheet.show(context);
    if (p != null) {
      ref.read(feedControllerProvider(_feed).notifier).upsert(p);
      if (mounted) AppSnackbar.show(context, 'Post published', success: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(feedControllerProvider(_feed));
    return Scaffold(
      appBar: AppBar(
        title: Text('Community', style: AppTypography.pageTitle),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => context.push('/search'),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: context.isCompact ? 84 : 0),
        child: FloatingActionButton.extended(
          onPressed: _create,
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.edit_rounded),
          label: const Text('Create Post'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                horizontal: context.hPad,
                vertical: 6,
              ),
              children: [
                for (final e in _feeds.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AppChip(
                      label: e.value,
                      selected: _feed == e.key,
                      onTap: () => setState(() => _feed = e.key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(feedControllerProvider(_feed).notifier).refresh(),
              child: st.loading
                  ? Padding(
                      padding: EdgeInsets.all(context.hPad),
                      child: const AppLoadingSkeleton(count: 3, height: 200),
                    )
                  : st.error != null && st.posts.isEmpty
                  ? AppErrorState(
                      error: st.error!,
                      onRetry: () => ref
                          .read(feedControllerProvider(_feed).notifier)
                          .refresh(),
                    )
                  : st.posts.isEmpty
                  ? ListView(
                      children: [
                        SizedBox(
                          height: 420,
                          child: AppEmptyState(
                            icon: _feed == 'following'
                                ? Icons.people_outline
                                : Icons.dynamic_feed_outlined,
                            title: _feed == 'following'
                                ? 'Follow people to fill this feed'
                                : 'Nothing here yet',
                            message:
                                'Be the first to share an update with the community.',
                            actionLabel: 'Create Post',
                            onAction: _create,
                          ),
                        ),
                      ],
                    )
                  : MaxWidth(
                      maxWidth: 680,
                      child: ListView.separated(
                        controller: _scroll,
                        padding: EdgeInsets.fromLTRB(
                          context.hPad,
                          8,
                          context.hPad,
                          160,
                        ),
                        itemCount: st.posts.length + (st.loadingMore ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (_, i) => i >= st.posts.length
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(16),
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            : PostCard(
                                post: st.posts[i],
                                feed: _feed,
                                onOpen: () => context.push(
                                  '/community/posts/${st.posts[i].id}',
                                ),
                              ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

final _commentsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, id) async =>
      (await ref
              .watch(apiClientProvider)
              .get<List<dynamic>>('/posts/$id/comments'))
          .cast<Json>(),
);

class PostDetailScreen extends ConsumerStatefulWidget {
  const PostDetailScreen({super.key, required this.postId});
  final String postId;
  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _comment = TextEditingController();
  Json? _replyTo;
  bool _sending = false;
  String get _detailKey => 'detail:${widget.postId}';

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_comment.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/posts/${widget.postId}/comments',
            data: {
              'body': _comment.text.trim(),
              if (_replyTo != null) 'parentId': _replyTo!['id'],
            },
          );
      _comment.clear();
      setState(() => _replyTo = null);
      ref.invalidate(_commentsProvider(widget.postId));
      ref.read(feedControllerProvider(_detailKey).notifier).refresh();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = ref.watch(feedControllerProvider(_detailKey));
    final comments = ref.watch(_commentsProvider(widget.postId));
    // Deleted, hidden or mistyped post: no comment list or composer to interact with.
    final missing = !post.loading && post.posts.isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Post')),
      body: Column(
        children: [
          Expanded(
            child: MaxWidth(
              maxWidth: 680,
              child: ListView(
                padding: EdgeInsets.all(context.hPad),
                children: [
                  if (post.loading)
                    const AppLoadingSkeleton(height: 200)
                  else if (post.error != null && post.posts.isEmpty)
                    AppErrorState(
                      error: post.error!,
                      onRetry: () => ref
                          .read(feedControllerProvider(_detailKey).notifier)
                          .refresh(),
                    )
                  else if (post.posts.isEmpty)
                    const AppEmptyState(
                      title: 'Post unavailable',
                      message: 'This post was removed.',
                    )
                  else
                    PostCard(post: post.posts.first, feed: _detailKey),
                  if (!missing) ...[
                    const SizedBox(height: 20),
                    Text('Comments', style: AppTypography.cardTitle),
                    const SizedBox(height: 12),
                    comments.when(
                      data: (list) => list.isEmpty
                          ? Text(
                              'No comments yet. Start the discussion.',
                              style: AppTypography.secondary,
                            )
                          : Column(
                              children: [
                                for (final c in list.where(
                                  (c) => c['parentId'] == null,
                                )) ...[
                                  _CommentTile(
                                    c: c,
                                    onReply: () => setState(() => _replyTo = c),
                                    postId: widget.postId,
                                  ),
                                  for (final r in list.where(
                                    (x) => x['parentId'] == c['id'],
                                  ))
                                    Padding(
                                      padding: const EdgeInsets.only(left: 44),
                                      child: _CommentTile(
                                        c: r,
                                        postId: widget.postId,
                                      ),
                                    ),
                                ],
                              ],
                            ),
                      loading: () =>
                          const AppLoadingSkeleton(count: 3, height: 56),
                      error: (e, _) => AppErrorState(
                        error: e,
                        onRetry: () =>
                            ref.invalidate(_commentsProvider(widget.postId)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!missing)
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_replyTo != null)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Replying to ${(_replyTo!['author'] as Json)['fullName']}',
                              style: AppTypography.caption,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Cancel reply',
                            iconSize: 18,
                            onPressed: () => setState(() => _replyTo = null),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _comment,
                            maxLength: 1000,
                            decoration: const InputDecoration(
                              hintText: 'Add a comment…',
                              counterText: '',
                              isDense: true,
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _sending
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : IconButton(
                                tooltip: 'Post comment',
                                onPressed: _send,
                                icon: const Icon(
                                  Icons.send_rounded,
                                  color: AppColors.primary,
                                ),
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

class _CommentTile extends ConsumerWidget {
  const _CommentTile({required this.c, required this.postId, this.onReply});
  final Json c;
  final String postId;
  final VoidCallback? onReply;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = MatchUser(c['author'] as Json);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: a.fullName, url: a.avatarUrl, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.fullName,
                        style: AppTypography.bodyStrong.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        c['body'] as String,
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Text(
                      Fmt.relative(
                        DateTime.parse(c['createdAt'] as String).toLocal(),
                      ),
                      style: AppTypography.caption,
                    ),
                    if (onReply != null)
                      TextButton(
                        onPressed: onReply,
                        child: const Text('Reply'),
                      ),
                    if (c['isMine'] == true)
                      TextButton(
                        onPressed: () async {
                          await ref
                              .read(apiClientProvider)
                              .delete<dynamic>('/comments/${c['id']}');
                          ref.invalidate(_commentsProvider(postId));
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        child: const Text('Delete'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
