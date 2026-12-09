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
import '../../founder_profile/data/profile_repository.dart';
import '../../founder_profile/presentation/wizard_widgets.dart';

class InvestorWizardScreen extends ConsumerStatefulWidget {
  const InvestorWizardScreen({super.key, this.editing = false});
  final bool editing;
  @override
  ConsumerState<InvestorWizardScreen> createState() =>
      _InvestorWizardScreenState();
}

class _InvestorWizardScreenState extends ConsumerState<InvestorWizardScreen> {
  static const steps = [
    'Personal information',
    'Firm & experience',
    'Investment preferences',
    'Portfolio & verification',
    'Review & publish',
  ];
  final _form = GlobalKey<FormState>();
  int _step = 0;
  bool _loading = true, _saving = false;
  final c = <String, TextEditingController>{};
  TextEditingController t(String k) =>
      c.putIfAbsent(k, TextEditingController.new);
  String? _avatar, _type;
  String _currency = 'INR', _verification = 'UNVERIFIED';
  Set<String> _industries = {}, _stages = {};
  List<String> _geos = [], _portfolio = [];
  bool _mentorship = false;
  int _completion = 0;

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
      final i = p.investor;
      setState(() {
        _avatar = a.avatarUrl;
        t('headline').text = a.headline ?? '';
        t('bio').text = a.bio ?? '';
        t('location').text = a.location ?? '';
        t('linkedin').text = a.linkedinUrl ?? '';
        t('website').text = a.website ?? '';
        if (i != null) {
          t('firm').text = i.firmName ?? '';
          _type = i.investorType;
          t('years').text = i.yearsExperience?.toString() ?? '';
          t('thesis').text = i.thesis ?? '';
          t('min').text = i.minInvestment?.toInt().toString() ?? '';
          t('max').text = i.maxInvestment?.toInt().toString() ?? '';
          _currency = i.currency;
          _industries = i.industries.map((e) => e.slug).toSet();
          _stages = i.preferredStages.toSet();
          _geos = i.preferredGeographies;
          _portfolio = i.portfolioCompanies;
          _mentorship = i.mentorshipAvailable;
          _verification = i.verificationStatus;
          _completion = i.completion;
          if (!widget.editing) {
            _step = (i.wizardStep - 1).clamp(0, steps.length - 1);
          }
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

  String? _s(String k) => t(k).text.trim().isEmpty ? null : t(k).text.trim();
  double? _d(String k) => t(k).text.trim().isEmpty
      ? null
      : double.tryParse(t(k).text.replaceAll(',', ''));

  Future<void> _next() async {
    if (_step < 4 && !(_form.currentState?.validate() ?? true)) return;
    if (_step == 2 && (_industries.isEmpty || _stages.isEmpty)) {
      return AppSnackbar.show(
        context,
        'Select at least one sector and one stage',
        error: true,
      );
    }
    setState(() => _saving = true);
    final repo = ref.read(profileRepositoryProvider);
    try {
      final next = _step + 2;
      switch (_step) {
        case 0:
          final r = await repo.updateBasics({
            'headline': _s('headline'),
            'bio': _s('bio'),
            'location': _s('location'),
            'linkedinUrl': _s('linkedin'),
            'website': _s('website'),
            'avatarUrl': _avatar,
          });
          await repo.updateInvestor({'wizardStep': next});
          ref
              .read(sessionProvider.notifier)
              .setAccount(Account.fromJson(r['account'] as Json));
        case 1:
          final r = await repo.updateInvestor({
            'firmName': _s('firm'),
            'investorType': _type,
            'yearsExperience': int.tryParse(t('years').text),
            'wizardStep': next,
          });
          _completion = r['completion'] as int;
        case 2:
          final r = await repo.updateInvestor({
            'thesis': _s('thesis'),
            'industries': _industries.toList(),
            'preferredStages': _stages.toList(),
            'minInvestment': _d('min'),
            'maxInvestment': _d('max'),
            'currency': _currency,
            'preferredGeographies': _geos,
            'wizardStep': next,
          });
          _completion = r['completion'] as int;
        case 3:
          final r = await repo.updateInvestor({
            'portfolioCompanies': _portfolio,
            'mentorshipAvailable': _mentorship,
            'wizardStep': next,
          });
          _completion = r['completion'] as int;
        case 4:
          final r = await repo.publish();
          ref
              .read(sessionProvider.notifier)
              .setAccount(Account.fromJson(r['account'] as Json));
          ref.invalidate(myProfileProvider);
          if (mounted) {
            AppSnackbar.show(
              context,
              widget.editing
                  ? 'Profile saved'
                  : 'Your investor profile is live!',
              success: true,
            );
            if (widget.editing) context.pop();
          }
          return;
      }
      setState(() => _step++);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _requestVerification() async {
    final f = await MediaPicker.file(
      extensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    try {
      String? uploadId;
      if (f != null) {
        uploadId =
            (await ref
                    .read(apiClientProvider)
                    .upload('verification', f.bytes, f.name))['id']
                as String;
      }
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/verification',
            data: {
              'uploadId': ?uploadId,
              'note': 'Investor verification request',
            },
          );
      setState(() => _verification = 'PENDING');
      if (mounted) {
        AppSnackbar.show(
          context,
          'Verification request submitted for review',
          success: true,
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    const gap = SizedBox(height: 16);
    final body = switch (_step) {
      0 => Column(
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
            hint: 'Venture Partner · Technology Investments',
            validator: (v) => Validators.required(v, 'Headline'),
          ),
          gap,
          AppTextField(
            label: 'Professional biography',
            controller: t('bio'),
            maxLines: 4,
            maxLength: 2000,
          ),
          gap,
          AppTextField(
            label: 'Location',
            controller: t('location'),
            prefixIcon: Icons.place_outlined,
          ),
          gap,
          AppTextField(
            label: 'LinkedIn URL',
            controller: t('linkedin'),
            validator: Validators.url,
            prefixIcon: Icons.link_rounded,
          ),
          gap,
          AppTextField(
            label: 'Website',
            controller: t('website'),
            validator: Validators.url,
            prefixIcon: Icons.language_rounded,
          ),
        ],
      ),
      1 => Column(
        children: [
          AppTextField(
            label: 'Investment firm',
            controller: t('firm'),
            hint: 'Leave empty if you invest independently',
          ),
          gap,
          AppDropdown<String>(
            label: 'Investor type',
            items: investorTypes,
            value: _type,
            onChanged: (v) => setState(() => _type = v),
            validator: (v) => v == null ? 'Select your investor type' : null,
          ),
          gap,
          AppTextField(
            label: 'Years of experience',
            controller: t('years'),
            keyboardType: TextInputType.number,
            validator: (v) => Validators.number(v),
          ),
        ],
      ),
      2 => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Investment thesis',
            controller: t('thesis'),
            maxLines: 5,
            hint:
                'What you invest in and why — used for AI compatibility matching',
          ),
          gap,
          ref
              .watch(industriesProvider)
              .when(
                data: (l) => ChipMultiSelect<String>(
                  label: 'Preferred sectors',
                  options: {for (final i in l) i.slug: i.name},
                  selected: _industries,
                  max: 16,
                  onChanged: (s) => setState(() => _industries = s),
                ),
                loading: () => const AppLoadingSkeleton(height: 40),
                error: (e, _) => AppErrorState(
                  error: e,
                  onRetry: () => ref.invalidate(industriesProvider),
                ),
              ),
          gap,
          ChipMultiSelect<String>(
            label: 'Preferred funding stages',
            options: fundingStages,
            selected: _stages,
            onChanged: (s) => setState(() => _stages = s),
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
              Expanded(
                child: AppTextField(
                  label: 'Minimum cheque',
                  controller: t('min'),
                  keyboardType: TextInputType.number,
                  validator: (v) => Validators.number(v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: 'Maximum cheque',
                  controller: t('max'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = Validators.number(v);
                    if (n != null) return n;
                    final mn = _d('min'), mx = _d('max');
                    return (mn != null && mx != null && mn > mx)
                        ? 'Must be ≥ minimum'
                        : null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Preview: ${Fmt.range(_d('min'), _d('max'), _currency)}',
            style: AppTypography.caption,
          ),
          gap,
          TagInput(
            label: 'Preferred geographic markets',
            values: _geos,
            onChanged: (v) => setState(() => _geos = v),
            hint: 'e.g. India, Southeast Asia, Global',
          ),
        ],
      ),
      3 => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TagInput(
            label: 'Portfolio companies',
            values: _portfolio,
            onChanged: (v) => setState(() => _portfolio = v),
            max: 50,
          ),
          gap,
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _mentorship,
            onChanged: (v) => setState(() => _mentorship = v),
            title: Text(
              'Available for mentorship',
              style: AppTypography.bodyStrong,
            ),
            subtitle: Text(
              'Show founders that you offer guidance',
              style: AppTypography.caption,
            ),
          ),
          gap,
          AppCard(
            shadow: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const VerifiedProfileBadge(size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'Professional verification',
                      style: AppTypography.cardTitle,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Optional. Upload a document (e.g. firm letter or SEBI/AIF registration). A FounderMatch reviewer checks it — badges are never assigned automatically.',
                  style: AppTypography.secondary,
                ),
                const SizedBox(height: 12),
                _verification == 'UNVERIFIED' || _verification == 'REJECTED'
                    ? AppSecondaryButton(
                        label: 'Request verification',
                        icon: Icons.upload_file_rounded,
                        onPressed: _requestVerification,
                      )
                    : AppBadge(
                        label: _verification == 'PENDING'
                            ? 'Under review'
                            : 'Verified',
                        color: _verification == 'VERIFIED'
                            ? AppColors.success
                            : AppColors.warning,
                      ),
              ],
            ),
          ),
        ],
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            shadow: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Profile completion', style: AppTypography.cardTitle),
                const SizedBox(height: 8),
                Text('$_completion% complete', style: AppTypography.secondary),
              ],
            ),
          ),
          gap,
          InfoRow(
            icon: Icons.business_rounded,
            label: 'Firm',
            value: _s('firm') ?? 'Independent',
          ),
          InfoRow(
            icon: Icons.category_outlined,
            label: 'Type',
            value: investorTypes[_type] ?? '—',
          ),
          InfoRow(
            icon: Icons.trending_up_rounded,
            label: 'Stages',
            value: _stages.map((s) => fundingStages[s]).join(', '),
          ),
          InfoRow(
            icon: Icons.payments_outlined,
            label: 'Cheque size',
            value: Fmt.range(_d('min'), _d('max'), _currency),
          ),
          InfoRow(
            icon: Icons.public_rounded,
            label: 'Markets',
            value: _geos.isEmpty ? 'Any' : _geos.join(', '),
          ),
          gap,
          TextButton(
            onPressed: () => setState(() => _step = 0),
            child: const Text('Edit from the beginning'),
          ),
        ],
      ),
    };
    return WizardScaffold(
      steps: steps,
      index: _step,
      formKey: _form,
      loading: _saving,
      title: widget.editing ? 'Edit profile' : 'Investor profile',
      onBack: _step > 0
          ? () => setState(() => _step--)
          : (widget.editing ? () => context.pop() : null),
      onExit: widget.editing
          ? null
          : () => ref.read(sessionProvider.notifier).logout(),
      nextLabel: _step == 4
          ? (widget.editing ? 'Save Profile' : 'Publish Profile')
          : null,
      onNext: _next,
      child: body,
    );
  }
}

/// Mentors complete a single personal-information step (advanced mentor features are post-MVP).
class MentorSetupScreen extends ConsumerStatefulWidget {
  const MentorSetupScreen({super.key});
  @override
  ConsumerState<MentorSetupScreen> createState() => _MentorSetupScreenState();
}

class _MentorSetupScreenState extends ConsumerState<MentorSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _headline = TextEditingController(),
      _bio = TextEditingController(),
      _location = TextEditingController();
  String? _avatar;
  bool _saving = false;

  @override
  void dispose() {
    _headline.dispose();
    _bio.dispose();
    _location.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WizardScaffold(
      steps: const ['Mentor profile'],
      index: 0,
      formKey: _form,
      loading: _saving,
      title: 'Mentor profile',
      nextLabel: 'Publish Profile',
      onExit: () => ref.read(sessionProvider.notifier).logout(),
      onNext: () async {
        if (!_form.currentState!.validate()) return;
        setState(() => _saving = true);
        try {
          final repo = ref.read(profileRepositoryProvider);
          await repo.updateBasics({
            'headline': _headline.text.trim(),
            'bio': _bio.text.trim(),
            'location': _location.text.trim(),
            'avatarUrl': _avatar,
          });
          final r = await repo.publish();
          ref
              .read(sessionProvider.notifier)
              .setAccount(Account.fromJson(r['account'] as Json));
        } catch (e) {
          if (context.mounted) AppSnackbar.error(context, e);
        } finally {
          if (mounted) setState(() => _saving = false);
        }
      },
      child: Column(
        children: [
          ImageUploadTile(
            label: 'Profile photo',
            url: _avatar,
            onUploaded: (u) => setState(() => _avatar = u),
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Professional headline',
            controller: _headline,
            validator: (v) => Validators.required(v, 'Headline'),
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'How you help founders',
            controller: _bio,
            maxLines: 4,
          ),
          const SizedBox(height: 16),
          AppTextField(label: 'Location', controller: _location),
          const SizedBox(height: 12),
          Text(
            'Mentors can discover founders, connect and message. Mentor-specific tools are on the roadmap.',
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
