import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../shared/models/models.dart';
import '../config/app_config.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.color = AppColors.surface,
    this.borderColor = AppColors.border,
    this.radius = AppRadius.card,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color borderColor;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
        boxShadow: shadow ? AppShadows.soft : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Network image with lavender placeholder and graceful error fallback.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.fallback,
    this.semanticLabel,
  });
  final String? url;
  final BoxFit fit;
  final Widget? fallback;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final fb =
        fallback ??
        Container(
          color: AppColors.lavender,
          child: const Center(
            child: Icon(
              Icons.image_outlined,
              color: AppColors.secondary,
              size: 40,
            ),
          ),
        );
    if (url == null || url!.isEmpty) return fb;
    return Semantics(
      image: true,
      label: semanticLabel,
      child: CachedNetworkImage(
        imageUrl: AppConfig.resolveUrl(url!),
        fit: fit,
        fadeInDuration: AppDurations.fast,
        placeholder: (_, _) => Container(color: AppColors.lavender),
        errorWidget: (_, _, _) => fb,
      ),
    );
  }
}

class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.url,
    this.size = 44,
    this.online,
    this.ring = false,
  });

  final String name;
  final String? url;
  final double size;
  final bool? online;
  final bool ring;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: const BoxDecoration(gradient: primaryGradient),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: AppTypography.bodyStrong.copyWith(
          color: Colors.white,
          fontSize: size * 0.36,
        ),
      ),
    );
    return Semantics(
      label: '$name avatar',
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            Container(
              padding: ring ? const EdgeInsets.all(2.5) : EdgeInsets.zero,
              decoration: ring
                  ? const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: primaryGradient,
                    )
                  : null,
              child: Container(
                padding: ring ? const EdgeInsets.all(2) : EdgeInsets.zero,
                decoration: ring
                    ? const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      )
                    : null,
                child: ClipOval(
                  child: SizedBox.expand(
                    child: url == null
                        ? fallback
                        : AppNetworkImage(url: url, fallback: fallback),
                  ),
                ),
              ),
            ),
            if (online != null)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: size * 0.28,
                  height: size * 0.28,
                  decoration: BoxDecoration(
                    color: online! ? AppColors.success : AppColors.border,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.color = AppColors.primary,
    this.background,
    this.icon,
    this.dense = false,
  });

  final String label;
  final Color color;
  final Color? background;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AppTypography.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: dense ? 11 : 12,
            ),
          ),
        ],
      ),
    );
  }
}

class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        decoration: BoxDecoration(
          color: selected ? AppColors.lavender : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.chip),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                      ),
                    if (icon != null && !selected)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          icon,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    Text(
                      label,
                      style: AppTypography.caption.copyWith(
                        color: selected
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VerifiedProfileBadge extends StatelessWidget {
  const VerifiedProfileBadge({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Verified by FounderMatch review',
    child: Icon(
      Icons.verified_rounded,
      color: AppColors.primary,
      size: size,
      semanticLabel: 'Verified',
    ),
  );
}

class FundingStageBadge extends StatelessWidget {
  const FundingStageBadge({
    super.key,
    required this.stage,
    this.onDark = false,
  });
  final String? stage;
  final bool onDark;
  @override
  Widget build(BuildContext context) => stage == null
      ? const SizedBox.shrink()
      : AppBadge(
          label: fundingStages[stage] ?? stage!,
          icon: Icons.trending_up_rounded,
          color: onDark ? Colors.white : AppColors.primary,
          background: onDark ? Colors.white.withValues(alpha: 0.2) : null,
        );
}

class CompatibilityBadge extends StatelessWidget {
  const CompatibilityBadge({
    super.key,
    required this.score,
    this.onDark = false,
  });
  final int? score;
  final bool onDark;
  @override
  Widget build(BuildContext context) {
    if (score == null) {
      return AppBadge(
        label: 'Compatibility unavailable',
        color: onDark ? Colors.white : AppColors.textSecondary,
        background: onDark ? Colors.white24 : AppColors.incoming,
        dense: true,
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        boxShadow: AppShadows.glow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            '$score% Compatibility',
            style: AppTypography.caption.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown on fictional seed data so demo content is never mistaken for real people.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key, this.onDark = false});
  final bool onDark;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Fictional demonstration profile',
    child: AppBadge(
      label: 'Demo',
      dense: true,
      color: onDark ? Colors.white : AppColors.warning,
      background: onDark ? Colors.black26 : AppColors.warningSoft,
      icon: Icons.science_outlined,
    ),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.section, semanticsLabel: title),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitle!, style: AppTypography.secondary),
                ),
            ],
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.lavender,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: AppTypography.secondary)),
        Flexible(
          child: Text(
            value,
            style: AppTypography.bodyStrong.copyWith(fontSize: 14),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    ),
  );
}
