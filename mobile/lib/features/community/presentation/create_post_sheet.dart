import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/utilities/media.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import 'post_card.dart';

/// Compose or edit a post: category, text, up to 4 images, optional poll.
class CreatePostSheet extends ConsumerStatefulWidget {
  const CreatePostSheet({super.key, this.editing});
  final Post? editing;

  static Future<Post?> show(BuildContext context, {Post? editing}) =>
      AppBottomSheet.show<Post>(
        context,
        builder: (_) => CreatePostSheet(editing: editing),
      );

  @override
  ConsumerState<CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends ConsumerState<CreatePostSheet> {
  late final _body = TextEditingController(text: widget.editing?.body ?? '');
  late String _category = widget.editing?.category ?? 'GENERAL';
  final _media = <(String id, String url)>[];
  List<TextEditingController>? _poll;
  bool _uploading = false, _posting = false;

  @override
  void dispose() {
    _body.dispose();
    for (final c in _poll ?? <TextEditingController>[]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addImage() async {
    final f = await MediaPicker.image();
    if (f == null) return;
    setState(() => _uploading = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .upload('post', f.bytes, f.name);
      setState(() => _media.add((r['id'] as String, r['url'] as String)));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submit() async {
    if (_body.text.trim().isEmpty) {
      return AppSnackbar.show(context, 'Write something to share', error: true);
    }
    final options = _poll
        ?.map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (_poll != null && (options == null || options.length < 2)) {
      return AppSnackbar.show(
        context,
        'Polls need at least 2 options',
        error: true,
      );
    }
    setState(() => _posting = true);
    try {
      final api = ref.read(apiClientProvider);
      final r = widget.editing != null
          ? await api.patch<Json>(
              '/posts/${widget.editing!.id}',
              data: {'body': _body.text.trim(), 'category': _category},
            )
          : await api.post<Json>(
              '/posts',
              data: {
                'body': _body.text.trim(),
                'category': _category,
                'mediaUploadIds': _media.map((m) => m.$1).toList(),
                'pollOptions': ?options,
              },
            );
      if (mounted) Navigator.pop(context, Post(r));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.editing != null ? 'Edit post' : 'Create post',
              style: AppTypography.section,
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final e in postCategories.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppChip(
                        label: e.value,
                        selected: _category == e.key,
                        onTap: () => setState(() => _category = e.key),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              maxLines: 7,
              minLines: 4,
              maxLength: 3000,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Share an update, milestone or insight…',
              ),
            ),
            if (_media.isNotEmpty)
              SizedBox(
                height: 90,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final m in _media)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: SizedBox(
                                width: 90,
                                height: 90,
                                child: AppNetworkImage(url: m.$2),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: IconButton(
                                tooltip: 'Remove image',
                                iconSize: 18,
                                onPressed: () =>
                                    setState(() => _media.remove(m)),
                                icon: const Icon(
                                  Icons.cancel_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (_poll != null) ...[
              const SizedBox(height: 8),
              for (var i = 0; i < _poll!.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _poll![i],
                    decoration: InputDecoration(
                      hintText: 'Option ${i + 1}',
                      isDense: true,
                    ),
                  ),
                ),
              Row(
                children: [
                  if (_poll!.length < 4)
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _poll!.add(TextEditingController())),
                      icon: const Icon(Icons.add),
                      label: const Text('Add option'),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() => _poll = null),
                    child: const Text('Remove poll'),
                  ),
                ],
              ),
            ],
            if (widget.editing == null)
              Row(
                children: [
                  IconButton(
                    tooltip: 'Add image',
                    onPressed: _uploading || _media.length >= 4
                        ? null
                        : _addImage,
                    icon: _uploading
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.image_outlined,
                            color: AppColors.primary,
                          ),
                  ),
                  IconButton(
                    tooltip: 'Add poll',
                    onPressed: _poll == null
                        ? () => setState(
                            () => _poll = [
                              TextEditingController(),
                              TextEditingController(),
                            ],
                          )
                        : null,
                    icon: const Icon(
                      Icons.poll_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                  const Spacer(),
                  Text('Images are public', style: AppTypography.caption),
                ],
              ),
            const SizedBox(height: 12),
            AppPrimaryButton(
              label: widget.editing != null ? 'Save changes' : 'Publish',
              onPressed: _submit,
              loading: _posting,
            ),
          ],
        ),
      ),
    );
  }
}
