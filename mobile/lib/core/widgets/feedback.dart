import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../networking/api_exception.dart';
import 'buttons.dart';

class AppLoadingSkeleton extends StatelessWidget {
  const AppLoadingSkeleton({
    super.key,
    this.height = 80,
    this.width = double.infinity,
    this.radius = AppRadius.card,
    this.count = 1,
    this.gap = 12,
  });

  final double height;
  final double width;
  final double radius;
  final int count;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Shimmer.fromColors(
        baseColor: AppColors.lavender,
        highlightColor: Colors.white,
        child: Column(
          children: List.generate(
            count,
            (i) => Padding(
              padding: EdgeInsets.only(bottom: i == count - 1 ? 0 : gap),
              child: Container(
                height: height,
                width: width,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(radius),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StateView extends StatelessWidget {
  const _StateView({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.color = AppColors.primary,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 42, color: color),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                style: AppTypography.section,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: AppTypography.secondary,
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 24),
                AppPrimaryButton(
                  label: actionLabel!,
                  onPressed: onAction,
                  expand: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });
  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => _StateView(
    icon: icon,
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

class AppErrorState extends StatelessWidget {
  const AppErrorState({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final e = ApiException.from(error);
    if (e.isOffline) return AppOfflineState(onRetry: onRetry);
    // A deleted or mistyped item will not appear on retry: say so and offer a way out instead.
    if (e.isNotFound) return AppNotFoundState(message: e.message);
    return _StateView(
      icon: e.isNotConfigured
          ? Icons.settings_suggest_outlined
          : Icons.error_outline_rounded,
      color: e.isNotConfigured ? AppColors.warning : AppColors.error,
      title: e.isNotConfigured
          ? 'Configuration required'
          : 'Something went wrong',
      message: e.message,
      actionLabel: onRetry == null ? null : 'Try again',
      onAction: onRetry,
    );
  }
}

/// Shown for missing items (HTTP 404) and unknown routes. Goes back when there is history, home otherwise.
class AppNotFoundState extends StatelessWidget {
  const AppNotFoundState({
    super.key,
    this.message = 'This page may have been moved or deleted.',
  });
  final String message;
  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final canPop = router?.canPop() ?? Navigator.canPop(context);
    return _StateView(
      icon: Icons.search_off_rounded,
      color: AppColors.textSecondary,
      title: "We couldn't find that",
      message: message,
      actionLabel: canPop ? 'Go back' : (router == null ? null : 'Go home'),
      onAction: () =>
          canPop ? Navigator.of(context).maybePop() : router?.go('/discover'),
    );
  }
}

class AppOfflineState extends StatelessWidget {
  const AppOfflineState({super.key, this.onRetry});
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => _StateView(
    icon: Icons.wifi_off_rounded,
    color: AppColors.textSecondary,
    title: "You're currently offline.",
    message: 'Reconnect to refresh your recommendations.',
    actionLabel: onRetry == null ? null : 'Retry',
    onAction: onRetry,
  );
}

/// Renders an [AsyncValue] with consistent loading / error / data handling.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    this.loading,
    this.onRetry,
  });
  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final Widget? loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      data: data,
      loading: () =>
          loading ??
          const Padding(
            padding: EdgeInsets.all(20),
            child: AppLoadingSkeleton(count: 4),
          ),
      error: (e, _) => AppErrorState(error: e, onRetry: onRetry),
    );
  }
}

abstract final class AppSnackbar {
  static void show(
    BuildContext context,
    String message, {
    bool error = false,
    bool success = false,
  }) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error
                  ? Icons.error_outline_rounded
                  : success
                  ? Icons.check_circle_outline_rounded
                  : Icons.info_outline_rounded,
              color: error
                  ? const Color(0xFFFCA5A5)
                  : success
                  ? const Color(0xFF6EE7B7)
                  : Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  static void error(BuildContext context, Object e) =>
      show(context, ApiException.from(e).message, error: true);
}

abstract final class AppDialog {
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    bool destructive = false,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message, style: AppTypography.secondary),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(
              foregroundColor: destructive
                  ? AppColors.error
                  : AppColors.primary,
            ),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return r ?? false;
  }
}

abstract final class AppBottomSheet {
  static Future<T?> show<T>(
    BuildContext context, {
    required Widget Function(BuildContext) builder,
    bool scrollControlled = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: scrollControlled,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: builder,
    );
  }
}

/// Small banner shown above content when the device is offline and cached data is displayed.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    color: AppColors.warningSoft,
    child: Row(
      children: [
        const Icon(Icons.cloud_off_rounded, size: 16, color: AppColors.warning),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            "You're offline — showing saved data.",
            style: AppTypography.caption.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}
