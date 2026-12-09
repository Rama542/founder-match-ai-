import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/utilities/media.dart';
import '../../../core/widgets/ai_widgets.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';

/// Multi-step profile wizard chrome: animated progress, step title, back / save & continue.
class WizardScaffold extends StatelessWidget {
  const WizardScaffold({
    super.key,
    required this.steps,
    required this.index,
    required this.child,
    required this.onNext,
    this.onBack,
    this.loading = false,
    this.nextLabel,
    this.formKey,
    this.title = 'Complete your profile',
    this.onExit,
  });

  final List<String> steps;
  final int index;
  final Widget child;
  final VoidCallback onNext;
  final VoidCallback? onBack;
  final bool loading;
  final String? nextLabel;
  final GlobalKey<FormState>? formKey;
  final String title;
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: Text(title),
        leading: onBack != null
            ? IconButton(
                tooltip: 'Previous step',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: onBack,
              )
            : null,
        actions: [
          if (onExit != null)
            TextButton(onPressed: onExit, child: const Text('Sign out')),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Step ${index + 1} of ${steps.length}',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${((index + 1) / steps.length * 100).round()}%',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AnimatedProgressIndicator(
                        value: (index + 1) / steps.length,
                      ),
                      const SizedBox(height: 16),
                      AnimatedSwitcher(
                        duration: AppDurations.medium,
                        child: Text(
                          steps[index],
                          key: ValueKey(index),
                          style: AppTypography.pageTitle,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Form(
                    key: formKey,
                    child: AnimatedSwitcher(
                      duration: AppDurations.medium,
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0.04, 0),
                            end: Offset.zero,
                          ).animate(a),
                          child: c,
                        ),
                      ),
                      child: SingleChildScrollView(
                        key: ValueKey(index),
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                        child: child,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Row(
                    children: [
                      if (onBack != null) ...[
                        Expanded(
                          child: AppSecondaryButton(
                            label: 'Back',
                            onPressed: loading ? null : onBack,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        flex: 2,
                        child: AppPrimaryButton(
                          label: nextLabel ?? 'Save & Continue',
                          onPressed: onNext,
                          loading: loading,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uploads an image to the API and reports the resulting public URL.
class ImageUploadTile extends ConsumerStatefulWidget {
  const ImageUploadTile({
    super.key,
    required this.label,
    required this.url,
    required this.onUploaded,
    this.purpose = 'avatar',
    this.circle = true,
    this.size = 96,
  });
  final String label;
  final String? url;
  final ValueChanged<String> onUploaded;
  final String purpose;
  final bool circle;
  final double size;

  @override
  ConsumerState<ImageUploadTile> createState() => _ImageUploadTileState();
}

class _ImageUploadTileState extends ConsumerState<ImageUploadTile> {
  double? _progress;
  PickedFile? _failed;

  Future<void> _upload(PickedFile f) async {
    setState(() {
      _progress = 0;
      _failed = null;
    });
    try {
      final r = await ref
          .read(apiClientProvider)
          .upload(
            widget.purpose,
            f.bytes,
            f.name,
            onProgress: (p) => setState(() => _progress = p),
          );
      widget.onUploaded(r['url'] as String);
    } catch (e) {
      setState(() => _failed = f);
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _pick() async {
    final f = await MediaPicker.image();
    if (f != null) await _upload(f);
  }

  @override
  Widget build(BuildContext context) {
    final shape = widget.circle ? BoxShape.circle : BoxShape.rectangle;
    return Row(
      children: [
        Semantics(
          button: true,
          label: 'Upload ${widget.label}',
          child: GestureDetector(
            onTap: _progress == null ? _pick : null,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: shape,
                borderRadius: widget.circle ? null : BorderRadius.circular(24),
                color: AppColors.lavender,
                border: Border.all(color: AppColors.secondary, width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.url != null)
                    AppNetworkImage(url: widget.url)
                  else
                    const Icon(
                      Icons.add_a_photo_outlined,
                      color: AppColors.primary,
                      size: 30,
                    ),
                  if (_progress != null)
                    Container(
                      color: Colors.white70,
                      child: Center(
                        child: CircularProgressIndicator(
                          value: _progress == 0 ? null : _progress,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.label, style: AppTypography.bodyStrong),
              Text(
                'JPG, PNG or WebP · up to 8 MB',
                style: AppTypography.caption,
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: _progress == null ? _pick : null,
                    child: Text(widget.url == null ? 'Upload' : 'Change'),
                  ),
                  if (_failed != null)
                    TextButton.icon(
                      onPressed: () => _upload(_failed!),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ChipMultiSelect<T> extends StatelessWidget {
  const ChipMultiSelect({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.max,
    this.label,
  });
  final Map<T, String> options;
  final Set<T> selected;
  final ValueChanged<Set<T>> onChanged;
  final int? max;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              label!,
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in options.entries)
              AppChip(
                label: e.value,
                selected: selected.contains(e.key),
                onTap: () {
                  final next = {...selected};
                  if (!next.remove(e.key)) {
                    if (max != null && next.length >= max!) {
                      return AppSnackbar.show(
                        context,
                        'You can select up to $max',
                      );
                    }
                    next.add(e.key);
                  }
                  onChanged(next);
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// Free-text tags (skills, geographies, portfolio companies).
class TagInput extends StatefulWidget {
  const TagInput({
    super.key,
    required this.label,
    required this.values,
    required this.onChanged,
    this.hint = 'Type and press enter',
    this.max = 25,
  });
  final String label;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final String hint;
  final int max;
  @override
  State<TagInput> createState() => _TagInputState();
}

class _TagInputState extends State<TagInput> {
  final _c = TextEditingController();

  void _add() {
    final v = _c.text.trim();
    if (v.isEmpty ||
        widget.values.contains(v) ||
        widget.values.length >= widget.max) {
      return;
    }
    widget.onChanged([...widget.values, v]);
    _c.clear();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            widget.label,
            style: AppTypography.caption.copyWith(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextField(
          controller: _c,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            hintText: widget.hint,
            suffixIcon: IconButton(
              tooltip: 'Add',
              icon: const Icon(
                Icons.add_circle_outline_rounded,
                color: AppColors.primary,
              ),
              onPressed: _add,
            ),
          ),
        ),
        if (widget.values.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in widget.values)
                InputChip(
                  label: Text(v),
                  onDeleted: () => widget.onChanged(
                    widget.values.where((x) => x != v).toList(),
                  ),
                  deleteButtonTooltipMessage: 'Remove $v',
                  backgroundColor: AppColors.lavender,
                  side: BorderSide.none,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class VisibilitySelector extends StatelessWidget {
  const VisibilitySelector({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            size: 16,
            color: AppColors.primary,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.caption.copyWith(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'PUBLIC', label: Text('Everyone')),
          ButtonSegment(value: 'MATCHES_ONLY', label: Text('Matches')),
          ButtonSegment(value: 'PRIVATE', label: Text('Only me')),
        ],
        selected: {value},
        onSelectionChanged: (s) => onChanged(s.first),
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: AppColors.lavender,
          selectedForegroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    ],
  );
}
