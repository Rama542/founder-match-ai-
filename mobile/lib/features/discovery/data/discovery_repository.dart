import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/api_client.dart';
import '../../../core/providers.dart';
import '../../../shared/models/models.dart' hide Json;

class DiscoveryPage {
  const DiscoveryPage(
    this.items,
    this.nextCursor,
    this.total,
    this.scoringAvailable,
  );
  final List<DiscoveryCard> items;
  final String? nextCursor;
  final int total;
  final bool scoringAvailable;
}

class SwipeResult {
  const SwipeResult({required this.matched, this.match});
  final bool matched;
  final Json? match;
}

class DiscoveryRepository {
  DiscoveryRepository(this._api);
  final ApiClient _api;

  Future<DiscoveryPage> fetch({
    required String mode,
    Map<String, dynamic> filters = const {},
    String? cursor,
  }) async {
    final r = await _api.get<Json>(
      '/discovery',
      query: {'mode': mode, 'cursor': cursor, 'limit': 10, ...filters},
    );
    return DiscoveryPage(
      (r['items'] as List).map((e) => DiscoveryCard(e as Json)).toList(),
      r['nextCursor'] as String?,
      r['total'] as int? ?? 0,
      r['scoringAvailable'] as bool? ?? false,
    );
  }

  Future<SwipeResult> swipe(String targetUserId, String direction) async {
    final r = await _api.post<Json>(
      '/swipes',
      data: {'targetUserId': targetUserId, 'direction': direction},
    );
    return SwipeResult(
      matched: r['matched'] as bool? ?? false,
      match: r['match'] as Json?,
    );
  }

  Future<String> undo() async =>
      (await _api.post<Json>('/swipes/undo'))['targetUserId'] as String;
  Future<void> shortlist(String userId) =>
      _api.post<dynamic>('/shortlists', data: {'targetUserId': userId});
  Future<void> unshortlist(String userId) =>
      _api.delete<dynamic>('/shortlists/$userId');
  Future<Json> loadPreferences() async =>
      Map<String, dynamic>.from(await _api.get<Map>('/discovery/preferences'));
  Future<void> savePreferences(Json filters) =>
      _api.put<dynamic>('/discovery/preferences', data: filters);
}

final discoveryRepositoryProvider = Provider(
  (ref) => DiscoveryRepository(ref.watch(apiClientProvider)),
);
