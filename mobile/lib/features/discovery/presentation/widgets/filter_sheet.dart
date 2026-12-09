import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/authentication/session_controller.dart';
import '../../../../core/design_system/tokens.dart';
import '../../../../core/design_system/typography.dart';
import '../../../../core/utilities/format.dart';
import '../../../../core/widgets/buttons.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../shared/models/models.dart';
import '../../../founder_profile/data/profile_repository.dart';
import '../../../founder_profile/presentation/wizard_widgets.dart';

/// Draggable filter sheet. Returns the new filter map (applied server-side) or null if dismissed.
class FilterSheet extends ConsumerStatefulWidget {
  const FilterSheet({super.key, required this.initial});
  final Map<String, dynamic> initial;

  static Future<Map<String, dynamic>?> show(
    BuildContext context,
    Map<String, dynamic> initial,
  ) => AppBottomSheet.show<Map<String, dynamic>>(
    context,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (c, sc) => FilterSheet(initial: initial)._withController(sc),
    ),
  );

  Widget _withController(ScrollController sc) =>
      _ScrollScope(controller: sc, child: this);

  @override
  ConsumerState<FilterSheet> createState() => _FilterSheetState();
}

class _ScrollScope extends InheritedWidget {
  const _ScrollScope({required this.controller, required super.child});
  final ScrollController controller;
  static ScrollController? of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<_ScrollScope>()?.controller;
  @override
  bool updateShouldNotify(covariant _ScrollScope old) => false;
}

class _FilterSheetState extends ConsumerState<FilterSheet> {
  late Set<String> _industries = _set('industries');
  late Set<String> _stages = _set('stages');
  late Set<String> _types = _set('investorTypes');
  late Set<String> _maturity = _set('productStatus');
  late RangeValues _amount = RangeValues(
    (widget.initial['minAmount'] as num?)?.toDouble() ?? 0,
    (widget.initial['maxAmount'] as num?)?.toDouble() ?? _maxAmount,
  );
  late double _minCompat =
      (widget.initial['minCompatibility'] as num?)?.toDouble() ?? 0;
  late bool _verified = widget.initial['verifiedOnly'] == true;
  late bool _recent = widget.initial['activeWithinDays'] != null;
  late final _location = TextEditingController(
    text: widget.initial['location'] as String? ?? '',
  );
  late double _minRevenue =
      (widget.initial['minRevenue'] as num?)?.toDouble() ?? 0;

  static const _maxAmount = 100000000.0; // ₹10Cr slider ceiling

  Set<String> _set(String k) => ((widget.initial[k] as List?) ?? const [])
      .map((e) => e.toString())
      .toSet();

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
    _industries = {};
    _stages = {};
    _types = {};
    _maturity = {};
    _amount = const RangeValues(0, _maxAmount);
    _minCompat = 0;
    _verified = false;
    _recent = false;
    _location.clear();
    _minRevenue = 0;
  });

  Map<String, dynamic> _build() => {
    if (_industries.isNotEmpty) 'industries': _industries.toList(),
    if (_stages.isNotEmpty) 'stages': _stages.toList(),
    if (_types.isNotEmpty) 'investorTypes': _types.toList(),
    if (_maturity.isNotEmpty) 'productStatus': _maturity.toList(),
    if (_amount.start > 0) 'minAmount': _amount.start.round(),
    if (_amount.end < _maxAmount) 'maxAmount': _amount.end.round(),
    if (_minCompat > 0) 'minCompatibility': _minCompat.round(),
    if (_verified) 'verifiedOnly': true,
    if (_recent) 'activeWithinDays': 7,
    if (_location.text.trim().isNotEmpty) 'location': _location.text.trim(),
    if (_minRevenue > 0) 'minRevenue': _minRevenue.round(),
  };

  @override
  Widget build(BuildContext context) {
    final isFounder = ref.watch(accountProvider)?.role == UserRole.founder;
    final count = _build().length;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(t, style: AppTypography.cardTitle.copyWith(fontSize: 16)),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
          child: Row(
            children: [
              Text('Filters', style: AppTypography.section),
              if (count > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      '$count',
                      style: AppTypography.caption.copyWith(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              TextButton(onPressed: _reset, child: const Text('Reset All')),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _ScrollScope.of(context),
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            children: [
              label('Industry'),
              ref
                  .watch(industriesProvider)
                  .when(
                    data: (l) => ChipMultiSelect<String>(
                      options: {for (final i in l) i.slug: i.name},
                      selected: _industries,
                      onChanged: (s) => setState(() => _industries = s),
                    ),
                    loading: () => const AppLoadingSkeleton(height: 40),
                    error: (e, _) => Text(e.toString()),
                  ),
              label(isFounder ? 'Preferred stage' : 'Startup stage'),
              ChipMultiSelect<String>(
                options: fundingStages,
                selected: _stages,
                onChanged: (s) => setState(() => _stages = s),
              ),
              if (isFounder) ...[
                label('Investor type'),
                ChipMultiSelect<String>(
                  options: investorTypes,
                  selected: _types,
                  onChanged: (s) => setState(() => _types = s),
                ),
              ] else ...[
                label('Startup maturity'),
                ChipMultiSelect<String>(
                  options: productStatuses,
                  selected: _maturity,
                  onChanged: (s) => setState(() => _maturity = s),
                ),
              ],
              label(isFounder ? 'Investment range' : 'Funding requirement'),
              Text(
                '${Fmt.money(_amount.start)} – ${_amount.end >= _maxAmount ? '${Fmt.money(_maxAmount)}+' : Fmt.money(_amount.end)}',
                style: AppTypography.secondary,
              ),
              RangeSlider(
                values: _amount,
                max: _maxAmount,
                divisions: 100,
                labels: RangeLabels(
                  Fmt.money(_amount.start),
                  Fmt.money(_amount.end),
                ),
                onChanged: (v) => setState(() => _amount = v),
              ),
              if (!isFounder) ...[
                label('Minimum monthly revenue'),
                Text(
                  _minRevenue == 0
                      ? 'Any (only public metrics are filterable)'
                      : '${Fmt.money(_minRevenue)}+ MRR',
                  style: AppTypography.secondary,
                ),
                Slider(
                  value: _minRevenue,
                  max: 5000000,
                  divisions: 50,
                  onChanged: (v) => setState(() => _minRevenue = v),
                ),
              ],
              label('Minimum compatibility'),
              Text(
                _minCompat == 0 ? 'Any' : '${_minCompat.round()}%+',
                style: AppTypography.secondary,
              ),
              Slider(
                value: _minCompat,
                max: 100,
                divisions: 20,
                onChanged: (v) => setState(() => _minCompat = v),
              ),
              label('Location'),
              TextField(
                controller: _location,
                decoration: const InputDecoration(
                  hintText: 'City or country',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _verified,
                onChanged: (v) => setState(() => _verified = v),
                title: const Text('Verified profiles only'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _recent,
                onChanged: (v) => setState(() => _recent = v),
                title: const Text('Recently active (7 days)'),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: AppPrimaryButton(
              label: count == 0
                  ? 'Apply Filters'
                  : 'Apply $count Filter${count == 1 ? '' : 's'}',
              onPressed: () => Navigator.pop(context, _build()),
            ),
          ),
        ),
      ],
    );
  }
}
