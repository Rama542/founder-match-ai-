import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/utilities/format.dart';
import '../../../core/utilities/media.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../data/profile_repository.dart';
import 'wizard_widgets.dart';

/// Six-step founder onboarding. Every step is saved as a draft on the server, so users can
/// leave and resume; the final step previews and publishes the profile.
class FounderWizardScreen extends ConsumerStatefulWidget {
  const FounderWizardScreen({super.key, this.editing = false});
  final bool editing;
  @override
  ConsumerState<FounderWizardScreen> createState() =>
      _FounderWizardScreenState();
}

class _FounderWizardScreenState extends ConsumerState<FounderWizardScreen> {
  static const steps = [
    'Personal information',
    'Startup identity',
    'Business idea',
    'Startup metrics',
    'Pitch & media',
    'Review & publish',
  ];
  final _form = GlobalKey<FormState>();
  int _step = 0;
  bool _loading = true;
  bool _saving = false;
  Startup? _startup;

  final c = <String, TextEditingController>{};
  TextEditingController t(String k) =>
      c.putIfAbsent(k, TextEditingController.new);
  String? _avatar, _logo, _cover, _stage, _product, _foundedAt;
  String _finVis = 'MATCHES_ONLY', _deckVis = 'MATCHES_ONLY', _currency = 'INR';
  List<String> _skills = [];
  Set<String> _industries = {};
  String? _uploadingDoc;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (a, p) = await ref.read(profileRepositoryProvider).me();
      final s = p.startup;
      setState(() {
        _avatar = a.avatarUrl;
        t('headline').text = a.headline ?? '';
        t('bio').text = a.bio ?? '';
        t('location').text = a.location ?? '';
        t('linkedin').text = a.linkedinUrl ?? '';
        t('education').text = p.education ?? '';
        t('experience').text = p.experience ?? '';
        _skills = p.skills;
        if (s != null) _fillStartup(s);
        if (!widget.editing) {
          _step = ((s?.wizardStep ?? 1) - 1).clamp(0, steps.length - 1);
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppSnackbar.error(context, e);
      }
    }
  }

  void _fillStartup(Startup s) {
    _startup = s;
    _logo = s.logoUrl;
    _cover = s.coverUrl;
    t('name').text = s.name;
    t('website').text = s.website ?? '';
    t('tagline').text = s.tagline ?? '';
    t('description').text = s.description ?? '';
    _foundedAt = s.foundedAt?.toIso8601String().substring(0, 10);
    t('hq').text = s.headquarters ?? '';
    t('team').text = s.teamSize?.toString() ?? '';
    _industries = s.industries.map((i) => i.slug).toSet();
    for (final k in [
      'problem',
      'solution',
      'targetMarket',
      'targetCustomers',
      'usp',
      'competitors',
      'businessModel',
      'revenueModel',
    ]) {
      t(k).text = (s.raw[k] as String?) ?? '';
    }
    _stage = s.stage;
    _product = s.productStatus;
    _currency = s.currency;
    t('fundingRequired').text = _num(s.fundingRequired);
    t('fundingRaised').text = _num(s.fundingRaised);
    final m = s.metrics;
    t('mrr').text = _num(m?.mrr);
    t('arr').text = _num(m?.arr);
    t('customers').text = m?.activeCustomers?.toString() ?? '';
    t('customerGrowth').text = _num(m?.customerGrowthPct);
    t('revenueGrowth').text = _num(m?.revenueGrowthPct);
    t('expenses').text = _num(m?.monthlyExpenses);
    t('runway').text = m?.runwayMonths?.toString() ?? '';
    t('demo').text = s.demoVideoUrl ?? '';
    t('intro').text = s.founderIntro ?? '';
    _finVis = s.financialsVisibility;
    _deckVis = s.pitchDeckVisibility;
  }

  String _num(double? v) => v == null
      ? ''
      : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());
  double? _d(String k) => t(k).text.trim().isEmpty
      ? null
      : double.tryParse(t(k).text.replaceAll(',', ''));
  int? _i(String k) =>
      t(k).text.trim().isEmpty ? null : int.tryParse(t(k).text.trim());
  String? _s(String k) => t(k).text.trim().isEmpty ? null : t(k).text.trim();

  Future<void> _saveStep() async {
    final repo = ref.read(profileRepositoryProvider);
    final next = (_step + 2).clamp(1, 6);
    switch (_step) {
      case 0:
        final r = await repo.updateBasics({
          'headline': _s('headline'),
          'bio': _s('bio'),
          'location': _s('location'),
          'linkedinUrl': _s('linkedin'),
          'avatarUrl': _avatar,
        });
        await repo.updateFounder({
          'education': _s('education'),
          'experience': _s('experience'),
          'skills': _skills,
          'wizardStep': next,
        });
        ref
            .read(sessionProvider.notifier)
            .setAccount(Account.fromJson(r['account'] as Json));
      case 1:
        final data = {
          'name': t('name').text.trim(),
          'logoUrl': _logo,
          'coverUrl': _cover,
          'website': _s('website'),
          'tagline': _s('tagline'),
          'description': _s('description'),
          'foundedAt': _foundedAt,
          'headquarters': _s('hq'),
          'teamSize': _i('team'),
          'industries': _industries.toList(),
          'wizardStep': next,
        };
        _startup = _startup == null
            ? await repo.createStartup(data)
            : await repo.updateStartup(_startup!.id, data);
      case 2:
        _startup = await repo.updateStartup(_startup!.id, {
          for (final k in [
            'problem',
            'solution',
            'targetMarket',
            'targetCustomers',
            'usp',
            'competitors',
            'businessModel',
            'revenueModel',
          ])
            k: _s(k),
          'wizardStep': next,
        });
      case 3:
        _startup = await repo.updateStartup(_startup!.id, {
          'stage': _stage,
          'productStatus': _product,
          'currency': _currency,
          'fundingRequired': _d('fundingRequired'),
          'fundingRaised': _d('fundingRaised'),
          'financialsVisibility': _finVis,
          'metrics': {
            'mrr': _d('mrr'),
            'arr': _d('arr'),
            'activeCustomers': _i('customers'),
            'customerGrowthPct': _d('customerGrowth'),
            'revenueGrowthPct': _d('revenueGrowth'),
            'monthlyExpenses': _d('expenses'),
            'runwayMonths': _i('runway'),
          },
          'wizardStep': next,
        });
      case 4:
        _startup = await repo.updateStartup(_startup!.id, {
          'demoVideoUrl': _s('demo'),
          'founderIntro': _s('intro'),
          'pitchDeckVisibility': _deckVis,
          'wizardStep': next,
        });
    }
  }

  Future<void> _next() async {
    if (_step < 5 && !(_form.currentState?.validate() ?? true)) return;
    if (_step == 1 && _industries.isEmpty) {
      return AppSnackbar.show(
        context,
        'Select at least one industry',
        error: true,
      );
    }
    setState(() => _saving = true);
    try {
      if (_step < 5) {
        await _saveStep();
        setState(() => _step++);
      } else {
        final r = await ref.read(profileRepositoryProvider).publish();
        ref
            .read(sessionProvider.notifier)
            .setAccount(Account.fromJson(r['account'] as Json));
        ref.invalidate(myProfileProvider);
        if (mounted) {
          AppSnackbar.show(
            context,
            widget.editing ? 'Profile saved' : 'Your profile is live!',
            success: true,
          );
          if (widget.editing) context.pop();
        }
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadDoc(String kind) async {
    final f = kind == 'PITCH_DECK'
        ? await MediaPicker.file()
        : await MediaPicker.image();
    if (f == null || _startup == null) return;
    setState(() => _uploadingDoc = kind);
    try {
      final api = ref.read(apiClientProvider);
      final up = await api.upload(
        kind == 'PITCH_DECK' ? 'pitch_deck' : 'product',
        f.bytes,
        f.name,
      );
      await ref
          .read(profileRepositoryProvider)
          .attachDocument(
            _startup!.id,
            uploadId: up['id'] as String,
            kind: kind,
            title: f.name,
            visibility: kind == 'PITCH_DECK' ? _deckVis : 'PUBLIC',
          );
      final s = await ref.read(profileRepositoryProvider).myStartup();
      setState(() => _startup = s);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _uploadingDoc = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return WizardScaffold(
      steps: steps,
      index: _step,
      formKey: _form,
      loading: _saving,
      title: widget.editing ? 'Edit profile' : 'Founder profile',
      onBack: _step > 0
          ? () => setState(() => _step--)
          : (widget.editing ? () => context.pop() : null),
      onExit: widget.editing
          ? null
          : () => ref.read(sessionProvider.notifier).logout(),
      nextLabel: _step == 5
          ? (widget.editing ? 'Save Profile' : 'Publish Profile')
          : null,
      onNext: _next,
      child: switch (_step) {
        0 => _personal(),
        1 => _identity(),
        2 => _business(),
        3 => _metrics(),
        4 => _media(),
        _ => _review(),
      },
    );
  }

  static const gap = SizedBox(height: 16);

  Widget _personal() => Column(
    children: [
      ImageUploadTile(
        label: 'Profile photo',
        url: _avatar,
        onUploaded: (u) => setState(() => _avatar = u),
      ),
      gap,
      AppTextField(
        label: 'Professional headline',
        controller: t('headline'),
        hint: 'Founder & CEO at AgroAI',
        validator: (v) => Validators.required(v, 'Headline'),
        maxLength: 160,
      ),
      gap,
      AppTextField(
        label: 'Biography',
        controller: t('bio'),
        maxLines: 4,
        maxLength: 2000,
        hint: 'What drives you and what you are building',
      ),
      gap,
      AppTextField(
        label: 'Location',
        controller: t('location'),
        prefixIcon: Icons.place_outlined,
        hint: 'Bengaluru, India',
      ),
      gap,
      AppTextField(
        label: 'LinkedIn URL',
        controller: t('linkedin'),
        prefixIcon: Icons.link_rounded,
        validator: Validators.url,
        keyboardType: TextInputType.url,
      ),
      gap,
      AppTextField(
        label: 'Education',
        controller: t('education'),
        maxLines: 2,
        hint: 'B.Tech, Computer Science — IIT Madras',
      ),
      gap,
      AppTextField(
        label: 'Work experience',
        controller: t('experience'),
        maxLines: 4,
        hint: 'Relevant roles, achievements and domain expertise',
      ),
      gap,
      TagInput(
        label: 'Skills',
        values: _skills,
        onChanged: (v) => setState(() => _skills = v),
        hint: 'e.g. Product, ML, Sales',
      ),
    ],
  );

  Widget _identity() {
    final industries = ref.watch(industriesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ImageUploadTile(
          label: 'Startup logo',
          url: _logo,
          purpose: 'logo',
          circle: false,
          onUploaded: (u) => setState(() => _logo = u),
        ),
        gap,
        ImageUploadTile(
          label: 'Cover / product image',
          url: _cover,
          purpose: 'cover',
          circle: false,
          onUploaded: (u) => setState(() => _cover = u),
        ),
        gap,
        AppTextField(
          label: 'Startup name',
          controller: t('name'),
          validator: (v) => Validators.required(v, 'Startup name'),
        ),
        gap,
        AppTextField(
          label: 'Tagline',
          controller: t('tagline'),
          hint: 'AI-Powered Agricultural Intelligence',
          maxLength: 200,
        ),
        gap,
        AppTextField(
          label: 'Description',
          controller: t('description'),
          maxLines: 5,
          validator: (v) => Validators.required(v, 'Description'),
        ),
        gap,
        AppTextField(
          label: 'Company website',
          controller: t('website'),
          validator: Validators.url,
          keyboardType: TextInputType.url,
          prefixIcon: Icons.language_rounded,
        ),
        gap,
        industries.when(
          data: (list) => ChipMultiSelect<String>(
            label: 'Industry (up to 5)',
            options: {for (final i in list) i.slug: i.name},
            selected: _industries,
            max: 5,
            onChanged: (s) => setState(() => _industries = s),
          ),
          loading: () => const AppLoadingSkeleton(height: 40),
          error: (e, _) => AppErrorState(
            error: e,
            onRetry: () => ref.invalidate(industriesProvider),
          ),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: AppTextField(
                label: 'Headquarters',
                controller: t('hq'),
                hint: 'Pune, India',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppTextField(
                label: 'Team size',
                controller: t('team'),
                keyboardType: TextInputType.number,
                validator: (v) => Validators.number(v),
              ),
            ),
          ],
        ),
        gap,
        Text(
          'Founding date',
          style: AppTypography.caption.copyWith(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        AppSecondaryButton(
          icon: Icons.calendar_today_rounded,
          label: _foundedAt == null
              ? 'Select date'
              : Fmt.date(DateTime.parse(_foundedAt!)),
          onPressed: () async {
            final d = await showDatePicker(
              context: context,
              firstDate: DateTime(1990),
              lastDate: DateTime.now(),
              initialDate: _foundedAt == null
                  ? DateTime.now()
                  : DateTime.parse(_foundedAt!),
            );
            if (d != null) {
              setState(() => _foundedAt = d.toIso8601String().substring(0, 10));
            }
          },
        ),
      ],
    );
  }

  Widget _business() => Column(
    children: [
      AppTextField(
        label: 'Problem statement',
        controller: t('problem'),
        maxLines: 4,
        validator: (v) => Validators.required(v, 'Problem statement'),
        hint: 'Who has the problem, how often, and what it costs them',
      ),
      gap,
      AppTextField(
        label: 'Proposed solution',
        controller: t('solution'),
        maxLines: 4,
        validator: (v) => Validators.required(v, 'Solution'),
      ),
      gap,
      AppTextField(
        label: 'Target market',
        controller: t('targetMarket'),
        maxLines: 3,
        hint: 'Include market size (e.g. TAM/SAM) where possible',
      ),
      gap,
      AppTextField(
        label: 'Target customers',
        controller: t('targetCustomers'),
        maxLines: 2,
      ),
      gap,
      AppTextField(
        label: 'Unique selling proposition',
        controller: t('usp'),
        maxLines: 3,
      ),
      gap,
      AppTextField(
        label: 'Competitors',
        controller: t('competitors'),
        maxLines: 2,
        hint: 'Comma-separated, e.g. Plantix, Cropin',
      ),
      gap,
      AppTextField(
        label: 'Business model',
        controller: t('businessModel'),
        maxLines: 3,
      ),
      gap,
      AppTextField(
        label: 'Revenue model',
        controller: t('revenueModel'),
        maxLines: 3,
        hint: 'Subscription, commission, licensing…',
      ),
    ],
  );

  Widget _money(String k, String label) => AppTextField(
    label: label,
    controller: t(k),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    validator: (v) => Validators.number(v),
    prefixIcon: Icons.currency_rupee_rounded,
  );

  Widget _metrics() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppDropdown<String>(
        label: 'Funding stage',
        items: fundingStages,
        value: _stage,
        onChanged: (v) => setState(() => _stage = v),
        validator: (v) => v == null ? 'Select a stage' : null,
      ),
      gap,
      AppDropdown<String>(
        label: 'Product development status',
        items: productStatuses,
        value: _product,
        onChanged: (v) => setState(() => _product = v),
      ),
      gap,
      AppDropdown<String>(
        label: 'Currency',
        items: const {
          'INR': 'INR (₹)',
          'USD': r'USD ($)',
          'EUR': 'EUR (€)',
          'GBP': 'GBP (£)',
        },
        value: _currency,
        onChanged: (v) => setState(() => _currency = v ?? 'INR'),
      ),
      gap,
      Row(
        children: [
          Expanded(child: _money('fundingRequired', 'Funding required')),
          const SizedBox(width: 12),
          Expanded(child: _money('fundingRaised', 'Already raised')),
        ],
      ),
      gap,
      Row(
        children: [
          Expanded(child: _money('mrr', 'Monthly recurring revenue')),
          const SizedBox(width: 12),
          Expanded(child: _money('arr', 'Annual recurring revenue')),
        ],
      ),
      gap,
      Row(
        children: [
          Expanded(
            child: AppTextField(
              label: 'Active customers',
              controller: t('customers'),
              keyboardType: TextInputType.number,
              validator: (v) => Validators.number(v),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AppTextField(
              label: 'Runway (months)',
              controller: t('runway'),
              keyboardType: TextInputType.number,
              validator: (v) => Validators.number(v),
            ),
          ),
        ],
      ),
      gap,
      Row(
        children: [
          Expanded(
            child: AppTextField(
              label: 'Customer growth % (MoM)',
              controller: t('customerGrowth'),
              keyboardType: TextInputType.number,
              validator: (v) => Validators.number(v),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AppTextField(
              label: 'Revenue growth % (MoM)',
              controller: t('revenueGrowth'),
              keyboardType: TextInputType.number,
              validator: (v) => Validators.number(v),
            ),
          ),
        ],
      ),
      gap,
      _money('expenses', 'Monthly operating expenses'),
      const SizedBox(height: 20),
      VisibilitySelector(
        label: 'Who can see financial metrics?',
        value: _finVis,
        onChanged: (v) => setState(() => _finVis = v),
      ),
      const SizedBox(height: 8),
      Text(
        'Pre-revenue? Leave revenue fields empty — early-stage startups are assessed relative to their stage.',
        style: AppTypography.caption,
      ),
    ],
  );

  Widget _media() {
    final docs = _startup?.documents ?? const <StartupDocument>[];
    final deck = docs.where((d) => d.kind == 'PITCH_DECK').firstOrNull;
    final images = docs
        .where((d) => d.kind != 'PITCH_DECK' && d.mimeType.startsWith('image/'))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          shadow: false,
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.lavender,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_outlined,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pitch deck (PDF)', style: AppTypography.bodyStrong),
                    Text(
                      deck?.title ?? 'Not uploaded · up to 25 MB',
                      style: AppTypography.caption,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              _uploadingDoc == 'PITCH_DECK'
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: () => _uploadDoc('PITCH_DECK'),
                      child: Text(deck == null ? 'Upload' : 'Replace'),
                    ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        VisibilitySelector(
          label: 'Who can view the pitch deck?',
          value: _deckVis,
          onChanged: (v) => setState(() => _deckVis = v),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Product images & screenshots',
                style: AppTypography.bodyStrong,
              ),
            ),
            _uploadingDoc == 'PRODUCT_IMAGE'
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton.icon(
                    onPressed: () => _uploadDoc('PRODUCT_IMAGE'),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Add'),
                  ),
          ],
        ),
        const SizedBox(height: 8),
        if (images.isEmpty)
          Text(
            'Add screenshots to help investors understand your product.',
            style: AppTypography.caption,
          )
        else
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 150,
                      height: 110,
                      child: AppNetworkImage(url: images[i].url),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: IconButton.filledTonal(
                      tooltip: 'Remove image',
                      iconSize: 16,
                      onPressed: () async {
                        await ref
                            .read(profileRepositoryProvider)
                            .removeDocument(_startup!.id, images[i].id);
                        final s = await ref
                            .read(profileRepositoryProvider)
                            .myStartup();
                        setState(() => _startup = s);
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        gap,
        AppTextField(
          label: 'Product demo video URL',
          controller: t('demo'),
          validator: Validators.url,
          keyboardType: TextInputType.url,
          prefixIcon: Icons.play_circle_outline_rounded,
        ),
        gap,
        AppTextField(
          label: 'Founder introduction',
          controller: t('intro'),
          maxLines: 3,
          hint: 'A short personal note to investors',
        ),
      ],
    );
  }

  Widget _review() {
    final s = _startup;
    if (s == null) return const SizedBox.shrink();
    Widget section(String title, int step, List<(String, String?)> rows) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AppCard(
            shadow: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: AppTypography.cardTitle),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _step = step),
                      child: const Text('Edit'),
                    ),
                  ],
                ),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 130,
                          child: Text(r.$1, style: AppTypography.caption),
                        ),
                        Expanded(
                          child: Text(
                            r.$2?.isNotEmpty == true ? r.$2! : 'Missing',
                            style: AppTypography.secondary.copyWith(
                              color: r.$2?.isNotEmpty == true
                                  ? AppColors.textPrimary
                                  : AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.lavender,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(Icons.task_alt_rounded, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Profile completion: ${s.completion}%. You can publish now and keep improving later.',
                  style: AppTypography.secondary.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        section('You', 0, [
          ('Headline', _s('headline')),
          ('Location', _s('location')),
          ('Skills', _skills.join(', ')),
        ]),
        section('Startup', 1, [
          ('Name', s.name),
          ('Tagline', s.tagline),
          ('Industries', s.industries.map((e) => e.name).join(', ')),
          ('Team size', s.teamSize?.toString()),
        ]),
        section('Business', 2, [
          ('Problem', s.problem),
          ('Solution', s.solution),
          ('Business model', s.businessModel),
        ]),
        section('Metrics', 3, [
          ('Stage', fundingStages[s.stage]),
          (
            'Funding required',
            s.fundingRequired == null
                ? null
                : Fmt.money(s.fundingRequired, s.currency),
          ),
          ('Customers', s.metrics?.activeCustomers?.toString()),
          ('Financials visible to', visibilityLabels[s.financialsVisibility]),
        ]),
        section('Pitch & media', 4, [
          (
            'Pitch deck',
            s.documents.any((d) => d.kind == 'PITCH_DECK') ? 'Uploaded' : null,
          ),
          ('Deck visible to', visibilityLabels[s.pitchDeckVisibility]),
        ]),
      ],
    );
  }
}
