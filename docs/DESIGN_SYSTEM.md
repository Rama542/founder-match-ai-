# Design system — Premium Purple & White

Source: `mobile/lib/core/design_system/` and `mobile/lib/core/widgets/`.

## Tokens
| Token | Value |
|---|---|
| primary / primaryDark | `#6955F5` / `#5038D8` |
| secondary / lavender | `#A78BFA` / `#F0EDFF` |
| background / surface | `#F8F7FC` / `#FFFFFF` |
| textPrimary / textSecondary | `#172033` / `#64748B` |
| border | `#E8E5F0` |
| success / warning / error / premium | `#10B981` / `#F59E0B` / `#EF4444` / `#FBBF24` |
| primaryGradient | `#6955F5 → #9277FF` (top-left → bottom-right), used only for CTAs, AI highlights and the match celebration |

Radii: card 24, profile card 32, input 16, button 16, chip 24, sheet 32. Spacing uses an 8-pt scale. Minimum touch target is 48 px.

## Typography — Plus Jakarta Sans (bundled, OFL)
Display 36/700 · Large heading 30/700 · Page title 26/600 · Section 20/600 · Card title 18/600 · Body 15.5 · Secondary 14 · Caption 12. All sizes scale with system text settings.

## Components
`AppPrimaryButton` (gradient, press-scale, loading), `AppSecondaryButton`, `AppIconButton` (badge), `AppTextField`, `AppPasswordField`, `AppDropdown`, `AppSearchBar`, `AppCard`, `AppAvatar` (initials gradient fallback, online dot, ring), `AppBadge`, `AppChip`, `VerifiedProfileBadge`, `FundingStageBadge`, `CompatibilityBadge`, `DemoBadge`, `AppLoadingSkeleton` (shimmer), `AppEmptyState`, `AppErrorState`, `AppOfflineState`, `AsyncView`, `AppSnackbar`, `AppDialog`, `AppBottomSheet`, `AIScoreRing`, `StarRating`, `AnimatedProgressIndicator`, `SwipeDeck` (the `AnimatedSwipeCard` engine), `DiscoveryCardView` (investor and startup cards), `MatchCelebrationOverlay`, `AnimatedNavigationBar`, `FounderMatchMark` and `FounderMatchWordmark`.

## Brand mark
An original mark: two interlocking rounded links (founder and investor) with an amber AI spark. It's drawn with `CustomPainter`, so it scales crisply and animates on the splash screen. `scripts/generate_icons.py` renders the same geometry into launcher icons; `flutter_launcher_icons` produces the Android adaptive, iOS and web/favicon assets.

## Accessibility
- Semantics labels on custom controls (swipe actions, score ring, stars, nav items with unread counts).
- Button alternatives for every gesture, and ←/→/↑ keyboard shortcuts on desktop.
- Reduced-motion support.
- Colour is never the only signal: overlays carry text and badges carry icons.
