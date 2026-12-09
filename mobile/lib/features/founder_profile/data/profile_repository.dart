import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/networking/api_client.dart';
import '../../../core/providers.dart';
import '../../../shared/models/models.dart' hide Json;

class ProfileRepository {
  ProfileRepository(this._api);
  final ApiClient _api;

  Future<(Account, Profile)> me() async {
    final r = await _api.get<Json>('/profiles/me');
    return (
      Account.fromJson(r['account'] as Json),
      Profile(r['profile'] as Json),
    );
  }

  Future<Profile> byId(String id) async =>
      Profile(await _api.get<Json>('/profiles/$id'));
  Future<Json> updateBasics(Json data) =>
      _api.patch<Json>('/profiles/me', data: data);
  Future<Json> updateFounder(Json data) =>
      _api.patch<Json>('/profiles/me/founder', data: data);
  Future<Json> updateInvestor(Json data) =>
      _api.patch<Json>('/profiles/me/investor', data: data);
  Future<Startup> createStartup(Json data) async =>
      Startup(await _api.post<Json>('/startups', data: data));
  Future<Startup> updateStartup(String id, Json data) async =>
      Startup(await _api.patch<Json>('/startups/$id', data: data));
  Future<Startup?> myStartup() async {
    final r = await _api.get<Json?>('/startups/mine');
    return r == null ? null : Startup(r);
  }

  Future<void> attachDocument(
    String startupId, {
    required String uploadId,
    required String kind,
    String? title,
    String visibility = 'MATCHES_ONLY',
  }) => _api.post<dynamic>(
    '/startups/$startupId/documents',
    data: {
      'uploadId': uploadId,
      'kind': kind,
      'title': ?title,
      'visibility': visibility,
    },
  );
  Future<void> removeDocument(String startupId, String docId) =>
      _api.delete<dynamic>('/startups/$startupId/documents/$docId');
  Future<Json> publish() => _api.post<Json>('/profiles/me/publish');
  Future<List<Industry>> industries() async => (await _api.get<List<dynamic>>(
    '/industries',
  )).map((e) => Industry.fromJson(e as Json)).toList();
}

final profileRepositoryProvider = Provider(
  (ref) => ProfileRepository(ref.watch(apiClientProvider)),
);

final industriesProvider = FutureProvider<List<Industry>>(
  (ref) => ref.watch(profileRepositoryProvider).industries(),
);

/// The signed-in user's own full profile (re-fetched when the account changes).
final myProfileProvider = FutureProvider.autoDispose<Profile>((ref) async {
  ref.watch(accountProvider.select((a) => a?.id));
  final (account, profile) = await ref.watch(profileRepositoryProvider).me();
  return profile;
});

final userProfileProvider = FutureProvider.autoDispose.family<Profile, String>(
  (ref, id) => ref.watch(profileRepositoryProvider).byId(id),
);
