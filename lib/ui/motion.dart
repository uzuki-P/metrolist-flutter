import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Spring-driven curve matching Compose Material 3 Expressive spring physics.
///
/// Curves with [dampingRatio] < 1.0 intentionally overshoot 1.0; use them for
/// spatial motion (scale, translation, weights, rotation) and keep clamped
/// effects curves for opacity.
class ExpressiveSpringCurve extends Curve {
  ExpressiveSpringCurve({
    required double dampingRatio,
    required double stiffness,
    required double settleSeconds,
  }) : _simulation = SpringSimulation(
         SpringDescription.withDampingRatio(
           mass: 1.0,
           stiffness: stiffness,
           ratio: dampingRatio,
         ),
         0.0,
         1.0,
         0.0,
       ),
       _settleSeconds = settleSeconds;

  final SpringSimulation _simulation;
  final double _settleSeconds;

  @override
  double transformInternal(double t) {
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;
    return _simulation.x(t * _settleSeconds);
  }
}

/// Centralized Material 3 Expressive and Metrolist+ v14 motion tokens.
class MetrolistMotion {
  MetrolistMotion._();

  // v14 spring curves (matched to desktopApp & shared Compose specs)
  static final Curve pressSpring = ExpressiveSpringCurve(
    dampingRatio: 0.6,
    stiffness: 500.0,
    settleSeconds: 0.45,
  );
  static final Curve hoverSpring = ExpressiveSpringCurve(
    dampingRatio: 0.75,
    stiffness: 420.0,
    settleSeconds: 0.40,
  );
  static final Curve spatialStandard = ExpressiveSpringCurve(
    dampingRatio: 0.82,
    stiffness: 380.0,
    settleSeconds: 0.38,
  );
  static final Curve spatialExit = ExpressiveSpringCurve(
    dampingRatio: 0.88,
    stiffness: 450.0,
    settleSeconds: 0.32,
  );
  static final Curve sidePaneEnter = ExpressiveSpringCurve(
    dampingRatio: 1.0,
    stiffness: 400.0,
    settleSeconds: 0.40,
  );
  // Flipped for CurvedAnimation.reverseCurve so exit starts immediately as
  // parent animates 1.0 -> 0.0 instead of stalling in the flat tail.
  static final Curve sidePaneExit = ExpressiveSpringCurve(
    dampingRatio: 1.0,
    stiffness: 1500.0,
    settleSeconds: 0.22,
  ).flipped;

  // v14 cubic-bezier curves
  static const Curve wideLyricsCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve emphasizedDecelerate = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve fastEffectsCurve = Curves.easeOutCubic;
  static const Curve artworkBoundsCurve = Curves.fastOutSlowIn;
  static const Curve popupEnterCurve = emphasizedDecelerate;
  static const Curve popupExitCurve = Curves.easeInCubic;

  static const fastSpatialDuration = Duration(milliseconds: 260);
  static const defaultSpatialDuration = Duration(milliseconds: 360);
  static const fastEffectsDuration = Duration(milliseconds: 150);
  static const defaultEffectsDuration = Duration(milliseconds: 220);
  static const fastSpatialCurve = Cubic(0.38, 1.21, 0.22, 1.0);
  static const defaultSpatialCurve = Cubic(0.34, 1.12, 0.20, 1.0);
  static const fastFadeCurve = Cubic(0.31, 0.94, 0.34, 1.0);
  static const defaultEffectsCurve = Cubic(0.34, 0.80, 0.34, 1.0);
  static const libraryTabDuration = Duration(milliseconds: 340);

  // Durations
  static const Duration fastEffectsIn = Duration(milliseconds: 200);
  static const Duration fastEffectsOut = Duration(milliseconds: 150);
  static const Duration popupEnterDuration = Duration(milliseconds: 150);
  static const Duration popupExitDuration = Duration(milliseconds: 100);
  static const Duration pressDuration = Duration(milliseconds: 300);
  static const Duration hoverDuration = Duration(milliseconds: 180);
  static const Duration railDuration = Duration(milliseconds: 340);
  static const Duration sidePaneEnterDuration = Duration(milliseconds: 300);
  static const Duration sidePaneExitDuration = Duration(milliseconds: 220);
  static const Duration overlayDrawerDuration = Duration(milliseconds: 280);
  static const Duration routeTransitionDuration = Duration(milliseconds: 260);
  static const Duration playerVisibilityDuration = Duration(milliseconds: 200);
  static const Duration artworkTransitionDuration = Duration(milliseconds: 300);
  static const Duration artworkResizeDuration = Duration(milliseconds: 400);
  static const Duration wideLyricsDuration = Duration(milliseconds: 420);
  static const Duration lyricScrollDuration = Duration(milliseconds: 400);
  static const Duration lyricLineFadeDuration = Duration(milliseconds: 240);

  /// Distance-paced scroll duration for synced lyric transitions.
  /// Short single-line advances stay snappy (280 ms) while larger jumps
  /// ease up to [lyricScrollDuration] (400 ms).
  static Duration lyricScrollDurationFor(
    double distancePx,
    double viewportHeight,
  ) {
    final absDist = distancePx.abs();
    final scaleRef = math.max(180.0, viewportHeight * 0.6);
    final t = ((absDist - 48.0) / scaleRef).clamp(0.0, 1.0);
    final ms = (280 + 120 * t).round();
    return Duration(milliseconds: ms);
  }

  /// True when system reduced-motion or accessible-navigation is active.
  static bool isReducedMotion(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
  }

  /// Resolves [normal] to [Duration.zero] under reduced motion.
  static Duration duration(BuildContext context, Duration normal) {
    return isReducedMotion(context) ? Duration.zero : normal;
  }

  /// Resolves [normal] to [Curves.linear] under reduced motion.
  static Curve curve(BuildContext context, Curve normal) {
    return isReducedMotion(context) ? Curves.linear : normal;
  }
}

/// Window width size classes matching v14 AdaptiveWidthBreakpoint.
enum AdaptiveWidthClass {
  compact, // < 600
  medium, // 600 .. < 840
  expanded, // 840 .. < 1200
  large, // 1200 .. < 1600
  extraLarge, // >= 1600
}

/// Responsive layout metrics mirrored from v14 desktopApp layouts & Player.kt.
class AdaptiveLayoutMetrics {
  const AdaptiveLayoutMetrics({
    required this.width,
    required this.height,
    required this.widthClass,
  });

  factory AdaptiveLayoutMetrics.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AdaptiveLayoutMetrics.fromSize(size);
  }

  factory AdaptiveLayoutMetrics.fromSize(Size size) {
    final w = size.width;
    final AdaptiveWidthClass cls;
    if (w >= 1600) {
      cls = AdaptiveWidthClass.extraLarge;
    } else if (w >= 1200) {
      cls = AdaptiveWidthClass.large;
    } else if (w >= 840) {
      cls = AdaptiveWidthClass.expanded;
    } else if (w >= 600) {
      cls = AdaptiveWidthClass.medium;
    } else {
      cls = AdaptiveWidthClass.compact;
    }
    return AdaptiveLayoutMetrics(
      width: w,
      height: size.height,
      widthClass: cls,
    );
  }

  final double width;
  final double height;
  final AdaptiveWidthClass widthClass;

  // Layout constants mirrored from v14 LayoutConstants.kt / AppLayouts.kt / Dimensions.kt
  static const double minimumPrimaryPaneWidth = 560.0;
  static const double minimumSidePaneWidth = 280.0;
  static const double defaultSidePaneWidth = 336.0;
  static const double resizeHandleWidth = 12.0;
  static const double mainContentPadding = 8.0;
  static const double railCollapsedWidth = 88.0;
  static const double railExpandedWidth = 220.0;

  bool get isCompact => widthClass == AdaptiveWidthClass.compact;
  bool get isMedium => widthClass == AdaptiveWidthClass.medium;
  bool get isExpandedOrWider =>
      widthClass.index >= AdaptiveWidthClass.expanded.index;

  /// Below 600dp switches to a bottom navigation bar like v14 ShortNavigationBarCompact.
  bool get useBottomNavBar => isCompact;

  /// Below 600dp hides the inline top bar search box behind a toggle icon.
  bool get hideTopBarSearch => isCompact;

  /// Player-specific breakpoints matching v14 StandardBottomPlayer (600 / 960 / 1280).
  bool get isPlayerCompact => width < 600.0;
  bool get isPlayerMedium => width >= 600.0 && width < 960.0;
  bool get isPlayerWide => width >= 960.0;

  /// Controls height mirroring v14 StandardBottomPlayer.
  double get playerControlsHeight {
    if (isPlayerCompact) return 38.0;
    if (isPlayerMedium) return 44.0;
    return 48.0;
  }

  /// Whether a supporting pane of width >= minimumSidePaneWidth can dock beside the main pane.
  static bool sideSheetOverlaysContent(double workspaceWidth) {
    final availableSupporting =
        workspaceWidth - minimumPrimaryPaneWidth - mainContentPadding * 2;
    return availableSupporting < minimumSidePaneWidth + resizeHandleWidth;
  }

  /// Max docked width allowed for the right side sheet inside [workspaceWidth].
  static double maxDockedSidePaneWidth(double workspaceWidth) {
    final available =
        workspaceWidth -
        minimumPrimaryPaneWidth -
        mainContentPadding * 2 -
        resizeHandleWidth;
    return math.max(minimumSidePaneWidth, available);
  }

  /// Wide landscape Now Playing condition matching v14 FullscreenPlayer.kt.
  static bool isWideNowPlaying(double maxWidth, double maxHeight) {
    return maxWidth >= 760.0 && maxWidth > maxHeight;
  }

  /// Proportional scale matching v14 FullscreenArtworkSize.kt.
  static double fullscreenPlayerScale(
    double availableWidth,
    double availableHeight,
  ) {
    final raw = math.min(
      (availableWidth - 48.0) / 650.0,
      availableHeight / 1030.0,
    );
    return raw.clamp(0.45, 1.0);
  }
}
