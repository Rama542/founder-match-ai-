import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../shared/models/models.dart';

@immutable
class FeedState {
  const FeedState({
    this.posts = const [],
    this.loading = true,
    this.error,
    this.cursor,
    this.loadingMore = false,
    this.hasMore = true,
  });
  final List<Post> posts;
  final bool loading, loadingMore, hasMore;
  final Object? error;
  final String? cursor;
  FeedState copyWith({
    List<Post>? posts,
    bool? loading,
    Object? error,
    bool clearError = false,
    String? cursor,
    bool? loadingMore,
    bool? hasMore,
  }) => FeedState(
    posts: posts ?? this.posts,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
    cursor: cursor ?? this.cursor,
    loadingMore: loadingMore ?? this.loadingMore,
    hasMore: hasMore ?? this.hasMore,
  );
}

/// Paginated feed with optimistic like/bookmark toggles (rolled back on failure).
class FeedController extends Notifier<FeedState> {
  FeedController(this.feed);
  final String
  feed; // for_you | following | startups | investors | funding | launches | insights | bookmarks | author:<id>

  @override
  FeedState build() {
    Future.microtask(refresh);
    return const FeedState();
  }

  Map<String, dynamic> get _query => feed.startsWith('author:')
      ? {'authorId': feed.substring(7)}
      : {'feed': feed};

  Future<void> refresh() async {
    state = state.copyWith(loading: state.posts.isEmpty, clearError: true);
    try {
      if (feed.startsWith('detail:')) {
        final p = await ref
            .read(apiClientProvider)
            .get<Json>('/posts/${feed.substring(7)}');
        state = FeedState(posts: [Post(p)], loading: false, hasMore: false);
        return;
      }
      final r = await ref
          .read(apiClientProvider)
          .get<Json>('/posts', query: {..._query, 'limit': 15});
      final posts = (r['items'] as List).map((e) => Post(e as Json)).toList();
      state = FeedState(
        posts: posts,
        loading: false,
        cursor: r['nextCursor'] as String?,
        hasMore: r['nextCursor'] != null,
      );
    } catch (e) {
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.loadingMore || state.cursor == null) return;
    state = state.copyWith(loadingMore: true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .get<Json>(
            '/posts',
            query: {..._query, 'limit': 15, 'cursor': state.cursor},
          );
      state = state.copyWith(
        posts: [
          ...state.posts,
          ...(r['items'] as List).map((e) => Post(e as Json)),
        ],
        cursor: r['nextCursor'] as String?,
        hasMore: r['nextCursor'] != null,
        loadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(loadingMore: false);
    }
  }

  void _replace(Post p) => state = state.copyWith(
    posts: [for (final x in state.posts) x.id == p.id ? p : x],
  );
  void upsert(Post p) => state.posts.any((x) => x.id == p.id)
      ? _replace(p)
      : state = state.copyWith(posts: [p, ...state.posts]);
  void remove(String id) => state = state.copyWith(
    posts: state.posts.where((p) => p.id != id).toList(),
  );

  Future<void> toggleLike(Post p) async {
    final liked = !p.likedByMe;
    _replace(
      p.copyWith({
        'likedByMe': liked,
        'likeCount': p.likeCount + (liked ? 1 : -1),
      }),
    );
    try {
      final api = ref.read(apiClientProvider);
      final r = liked
          ? await api.post<Json>('/posts/${p.id}/like')
          : await api.delete<Json>('/posts/${p.id}/like');
      _replace(
        p.copyWith({'likedByMe': r['liked'], 'likeCount': r['likeCount']}),
      );
    } catch (e) {
      _replace(p);
      rethrow;
    }
  }

  Future<void> toggleBookmark(Post p) async {
    final b = !p.bookmarkedByMe;
    _replace(p.copyWith({'bookmarkedByMe': b}));
    try {
      final api = ref.read(apiClientProvider);
      b
          ? await api.post<dynamic>('/posts/${p.id}/bookmark')
          : await api.delete<dynamic>('/posts/${p.id}/bookmark');
      if (!b && feed == 'bookmarks') remove(p.id);
    } catch (e) {
      _replace(p);
      rethrow;
    }
  }

  Future<void> vote(Post p, String optionId) async {
    final r = await ref
        .read(apiClientProvider)
        .post<Json>('/posts/${p.id}/poll/vote', data: {'optionId': optionId});
    _replace(Post(r));
  }

  Future<void> delete(Post p) async {
    await ref.read(apiClientProvider).delete<dynamic>('/posts/${p.id}');
    remove(p.id);
  }
}

final feedControllerProvider =
    NotifierProvider.family<FeedController, FeedState, String>(
      FeedController.new,
    );
