import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/models.dart';
import '../data/discovery_repository.dart';

@immutable
class DiscoveryState {
  const DiscoveryState({
    this.cards = const [],
    this.cursor,
    this.loading = true,
    this.error,
    this.mode = 'recommended',
    this.filters = const {},
    this.history = const [],
    this.scoringAvailable = true,
    this.total = 0,
    this.exhausted = false,
  });

  final List<DiscoveryCard> cards;
  final String? cursor;
  final bool loading;
  final Object? error;
  final String mode;
  final Map<String, dynamic> filters;
  final List<DiscoveryCard> history; // recently swiped cards (for undo)
  final bool scoringAvailable;
  final int total;
  final bool exhausted;

  int get activeFilterCount => filters.values
      .where((v) => v != null && !(v is List && v.isEmpty) && v != false)
      .length;

  DiscoveryState copyWith({
    List<DiscoveryCard>? cards,
    String? cursor,
    bool clearCursor = false,
    bool? loading,
    Object? error,
    bool clearError = false,
    String? mode,
    Map<String, dynamic>? filters,
    List<DiscoveryCard>? history,
    bool? scoringAvailable,
    int? total,
    bool? exhausted,
  }) => DiscoveryState(
    cards: cards ?? this.cards,
    cursor: clearCursor ? null : (cursor ?? this.cursor),
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
    mode: mode ?? this.mode,
    filters: filters ?? this.filters,
    history: history ?? this.history,
    scoringAvailable: scoringAvailable ?? this.scoringAvailable,
    total: total ?? this.total,
    exhausted: exhausted ?? this.exhausted,
  );
}

/// Deck state: pagination/prefetch, optimistic swipes with rollback, undo and shortlist.
class DiscoveryController extends Notifier<DiscoveryState> {
  DiscoveryRepository get _repo => ref.read(discoveryRepositoryProvider);
  final _seen = <String>{};

  @override
  DiscoveryState build() {
    Future.microtask(_init);
    return const DiscoveryState();
  }

  Future<void> _init() async {
    try {
      final prefs = await _repo.loadPreferences();
      state = state.copyWith(filters: prefs);
    } catch (_) {
      // Saved filters are optional; continue with defaults.
    }
    await reload();
  }

  Future<void> reload() async {
    _seen.clear();
    state = state.copyWith(
      loading: true,
      clearError: true,
      cards: const [],
      clearCursor: true,
      exhausted: false,
    );
    await _fetch();
  }

  Future<void> _fetch() async {
    try {
      final page = await _repo.fetch(
        mode: state.mode,
        filters: state.filters,
        cursor: state.cursor,
      );
      final fresh = page.items.where((c) => _seen.add(c.userId)).toList();
      state = state.copyWith(
        cards: [...state.cards, ...fresh],
        cursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loading: false,
        scoringAvailable: page.scoringAvailable,
        total: page.total,
        exhausted: page.nextCursor == null,
      );
    } catch (e) {
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> setMode(String mode) async {
    if (mode == state.mode) return;
    state = state.copyWith(mode: mode);
    await reload();
  }

  Future<void> applyFilters(
    Map<String, dynamic> filters, {
    bool save = true,
  }) async {
    state = state.copyWith(filters: filters);
    if (save) {
      try {
        await _repo.savePreferences(filters);
      } catch (_) {}
    }
    await reload();
  }

  /// Removes the card immediately (optimistic) and persists the swipe.
  /// On failure the card is restored to the top of the deck and the error is rethrown.
  Future<SwipeResult> swipe(
    DiscoveryCard card, {
    required bool interested,
  }) async {
    final before = state.cards;
    state = state.copyWith(
      cards: before.where((c) => c.userId != card.userId).toList(),
      history: [card, ...state.history].take(5).toList(),
    );
    if (state.cards.length < 3 && !state.exhausted) _fetch();
    try {
      return await _repo.swipe(card.userId, interested ? 'INTERESTED' : 'PASS');
    } catch (e) {
      state = state.copyWith(
        cards: [card, ...state.cards.where((c) => c.userId != card.userId)],
        history: state.history.where((c) => c.userId != card.userId).toList(),
      );
      rethrow;
    }
  }

  Future<void> undo() async {
    final target = await _repo.undo();
    final card = state.history.where((c) => c.userId == target).firstOrNull;
    state = state.copyWith(
      history: state.history.where((c) => c.userId != target).toList(),
      cards: card == null ? state.cards : [card, ...state.cards],
    );
    if (card == null) await reload();
  }

  Future<void> shortlist(DiscoveryCard card) => _repo.shortlist(card.userId);
}

final discoveryControllerProvider =
    NotifierProvider<DiscoveryController, DiscoveryState>(
      DiscoveryController.new,
    );
