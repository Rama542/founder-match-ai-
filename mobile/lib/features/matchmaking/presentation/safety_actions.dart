import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';

/// Shared report / block flows used across profiles, posts, comments and chats.
abstract final class SafetyActions {
  static const reasons = {
    'SPAM': 'Spam',
    'HARASSMENT': 'Harassment',
    'FRAUD': 'Fraud or scam',
    'INAPPROPRIATE': 'Inappropriate content',
    'IMPERSONATION': 'Impersonation',
    'OTHER': 'Other',
  };

  static Future<void> report(
    BuildContext context,
    WidgetRef ref, {
    required String targetType,
    required String targetId,
  }) async {
    String reason = 'SPAM';
    final details = TextEditingController();
    final ok = await AppBottomSheet.show<bool>(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(c).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Report', style: AppTypography.section),
              const SizedBox(height: 4),
              Text(
                'Reports are confidential and reviewed by our moderation team.',
                style: AppTypography.secondary,
              ),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: reason,
                onChanged: (v) => set(() => reason = v!),
                child: Column(
                  children: [
                    for (final e in reasons.entries)
                      RadioListTile<String>(
                        value: e.key,
                        title: Text(e.value),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                  ],
                ),
              ),
              TextField(
                controller: details,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Additional details (optional)',
                ),
              ),
              const SizedBox(height: 16),
              AppPrimaryButton(
                label: 'Submit report',
                onPressed: () => Navigator.pop(c, true),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/reports',
            data: {
              'targetType': targetType,
              'targetId': targetId,
              'reason': reason,
              if (details.text.trim().isNotEmpty)
                'details': details.text.trim(),
            },
          );
      if (context.mounted) {
        AppSnackbar.show(
          context,
          'Thanks — our team will review this report',
          success: true,
        );
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, e);
    }
  }

  static Future<bool> block(
    BuildContext context,
    WidgetRef ref, {
    required String userId,
    required String name,
  }) async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Block $name?',
      message:
          'You won’t see each other in discovery, search, community or messages. Pending meetings and requests will be cancelled.',
      confirmLabel: 'Block',
      destructive: true,
    );
    if (!ok) return false;
    try {
      await ref
          .read(apiClientProvider)
          .post<dynamic>('/blocks', data: {'userId': userId});
      if (context.mounted) AppSnackbar.show(context, '$name has been blocked');
      return true;
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, e);
      return false;
    }
  }
}
