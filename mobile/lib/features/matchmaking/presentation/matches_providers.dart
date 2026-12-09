import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/socket_service.dart';
import '../../../core/providers.dart';
import '../../../shared/models/models.dart';

/// Active matches. Cached locally so the list can be viewed offline.
final matchesProvider = FutureProvider<List<MatchItem>>((ref) async {
  ref.watch(
    realtimeEventsProvider.select(
      (e) =>
          e.value?.name == 'notification:new' &&
              (e.value?.data as Map?)?['type'] == 'MATCH'
          ? e.value
          : null,
    ),
  );
  final cache = ref.read(localCacheProvider);
  try {
    final list = await ref
        .watch(apiClientProvider)
        .get<List<dynamic>>('/matches');
    await cache.put('matches', list);
    return list.map((e) => MatchItem(e as Json)).toList();
  } catch (e) {
    final cached = cache.get<List<dynamic>>('matches');
    if (cached != null) return cached.map((e) => MatchItem(e as Json)).toList();
    rethrow;
  }
});

final connectionRequestsProvider = FutureProvider.autoDispose<List<Json>>((
  ref,
) async {
  final list = await ref
      .watch(apiClientProvider)
      .get<List<dynamic>>('/connections', query: {'box': 'incoming'});
  return list.cast<Json>();
});

final shortlistProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final list = await ref
      .watch(apiClientProvider)
      .get<List<dynamic>>('/shortlists');
  return list.cast<Json>();
});
