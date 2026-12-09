import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _c = TextEditingController();
  Timer? _debounce;
  String _type = 'all';
  Json? _results;
  Json? _suggest;
  bool _loading = false;
  Object? _error;

  static const _types = {
    'all': 'All',
    'founders': 'Founders',
    'investors': 'Investors',
    'startups': 'Startups',
    'posts': 'Posts',
    'industries': 'Industries',
  };

  @override
  void initState() {
    super.initState();
    _loadSuggestions('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _c.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions(String q) async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .get<Json>('/search/suggestions', query: {'q': q});
      if (mounted) setState(() => _suggest = r);
    } catch (_) {}
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (v.trim().isEmpty) {
        setState(() => _results = null);
        _loadSuggestions('');
      } else {
        _loadSuggestions(v.trim());
        _search(v.trim());
      }
    });
  }

  Future<void> _search(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref
          .read(apiClientProvider)
          .get<Json>('/search', query: {'q': q, 'type': _type});
      if (mounted && _c.text.trim() == q) setState(() => _results = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _use(String q) {
    _c.text = q;
    _c.selection = TextSelection.collapsed(offset: q.length);
    _search(q);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: AppSearchBar(
            controller: _c,
            autofocus: true,
            hint: 'Search founders, startups, investors…',
            onChanged: _onChanged,
            onSubmitted: (v) => v.trim().isEmpty ? null : _search(v.trim()),
            onClear: () {
              _c.clear();
              _onChanged('');
            },
          ),
        ),
      ),
      body: MaxWidth(
        child: Column(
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
                  for (final e in _types.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppChip(
                        label: e.value,
                        selected: _type == e.key,
                        onTap: () {
                          setState(() => _type = e.key);
                          if (_c.text.trim().isNotEmpty) {
                            _search(_c.text.trim());
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return AppErrorState(
        error: _error!,
        onRetry: () => _search(_c.text.trim()),
      );
    }
    if (_results == null) {
      final recent = ((_suggest?['recent'] as List?) ?? const [])
          .cast<String>();
      final sugg = ((_suggest?['suggestions'] as List?) ?? const [])
          .cast<String>();
      return ListView(
        padding: EdgeInsets.all(context.hPad),
        children: [
          if (recent.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent searches',
                    style: AppTypography.cardTitle,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(apiClientProvider)
                        .delete<dynamic>('/search/history');
                    _loadSuggestions('');
                  },
                  child: const Text('Clear history'),
                ),
              ],
            ),
            for (final r in recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.history_rounded),
                title: Text(r),
                onTap: () => _use(r),
              ),
          ],
          if (sugg.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Suggestions', style: AppTypography.cardTitle),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in sugg)
                  ActionChip(label: Text(s), onPressed: () => _use(s)),
              ],
            ),
          ],
        ],
      );
    }
    final r = _results!;
    final sections = <Widget>[];
    void section(String title, List items, Widget Function(Json) tile) {
      if (items.isEmpty) return;
      sections.add(
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(title, style: AppTypography.cardTitle),
        ),
      );
      sections.addAll(items.cast<Json>().map(tile));
    }

    Widget person(Json u, String sub) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AppAvatar(
        name: u['fullName'] as String,
        url: u['avatarUrl'] as String?,
      ),
      title: Text(u['fullName'] as String),
      subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: u['isDemo'] == true ? const DemoBadge() : null,
      onTap: () => context.push('/profile/${u['id']}'),
    );

    section(
      'Founders',
      (r['founders'] as List?) ?? const [],
      (u) => person(
        u,
        ((u['startups'] as List?)?.firstOrNull as Json?)?['name'] as String? ??
            u['headline'] as String? ??
            'Founder',
      ),
    );
    section(
      'Investors',
      (r['investors'] as List?) ?? const [],
      (u) => person(
        u,
        (u['investorProfile'] as Json?)?['firmName'] as String? ??
            u['headline'] as String? ??
            'Investor',
      ),
    );
    section(
      'Startups',
      (r['startups'] as List?) ?? const [],
      (s) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(
            dimension: 44,
            child: AppNetworkImage(
              url: s['logoUrl'] as String?,
              fallback: Container(
                color: AppColors.lavender,
                child: const Icon(
                  Icons.business_rounded,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ),
        title: Text(s['name'] as String),
        subtitle: Text(
          '${fundingStages[s['stage']] ?? ''} · ${Fmt.money(s['fundingRequired'] as num?, s['currency'] as String? ?? 'INR')}',
        ),
        onTap: () => context.push('/profile/${s['ownerId']}'),
      ),
    );
    section(
      'Posts',
      (r['posts'] as List?) ?? const [],
      (p) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.article_outlined, color: AppColors.primary),
        title: Text(
          p['body'] as String,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text((p['author'] as Json)['fullName'] as String),
        onTap: () => context.push('/community/posts/${p['id']}'),
      ),
    );
    section(
      'Industries',
      (r['industries'] as List?) ?? const [],
      (i) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.category_outlined),
        title: Text(i['name'] as String),
        onTap: () => _use(i['name'] as String),
      ),
    );

    if (sections.isEmpty) {
      return AppEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results',
        message: 'Try a different keyword or category.',
      );
    }
    return ListView(
      padding: EdgeInsets.symmetric(horizontal: context.hPad),
      children: sections,
    );
  }
}
