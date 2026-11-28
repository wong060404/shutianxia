import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/models/app_settings.dart';

/// GPU-composited page-turn effect wrapper for pages inside [PageView.builder].
///
/// Passes [child] via [AnimatedBuilder.child] so the underlying [RepaintBoundary]
/// text page is never rebuilt during finger-tracking swipes or tap transitions,
/// keeping 60/120fps fluidity even on 100+ MB books.
class ReaderPageTurnTransformer extends StatelessWidget {
  const ReaderPageTurnTransformer({
    super.key,
    required this.controller,
    required this.pageIndex,
    required this.viewportWidth,
    required this.effect,
    required this.palette,
    required this.child,
  });

  final PageController controller;
  final int pageIndex;
  final double viewportWidth;
  final ReaderPageTurnEffect effect;
  final ReaderPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final disableMotion = MediaQuery.of(context).disableAnimations;
    final effectiveEffect = disableMotion ? ReaderPageTurnEffect.none : effect;

    if (effectiveEffect == ReaderPageTurnEffect.slide) {
      return child;
    }

    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, cachedChild) {
        final content = cachedChild ?? const SizedBox.shrink();
        final currentPage =
            (controller.hasClients && controller.position.haveDimensions)
            ? (controller.page ?? controller.initialPage.toDouble())
            : controller.initialPage.toDouble();
        final delta = pageIndex - currentPage;

        if (delta.abs() >= 1.0) {
          return const SizedBox.shrink();
        }

        return switch (effectiveEffect) {
          ReaderPageTurnEffect.none => _buildInstant(delta, content),
          ReaderPageTurnEffect.fade => _buildFade(delta, content),
          ReaderPageTurnEffect.cover => _buildCover(delta, content),
          ReaderPageTurnEffect.simulation => _buildSimulation(delta, content),
          ReaderPageTurnEffect.slide => content,
        };
      },
    );
  }

  Widget _buildInstant(double delta, Widget content) {
    if (delta.abs() > 0.5) {
      return const SizedBox.shrink();
    }
    return Transform.translate(
      offset: Offset(-delta * viewportWidth, 0),
      child: ColoredBox(color: palette.background, child: content),
    );
  }

  Widget _buildFade(double delta, Widget content) {
    final opacity = (1.0 - delta.abs()).clamp(0.0, 1.0);
    return Transform.translate(
      offset: Offset(-delta * viewportWidth, 0),
      child: Opacity(
        opacity: opacity,
        child: ColoredBox(color: palette.background, child: content),
      ),
    );
  }

  Widget _buildCover(double delta, Widget content) {
    if (delta <= 0) {
      // Top leaving page sliding off to the left with a crisp drop shadow.
      final progress = (-delta).clamp(0.0, 1.0);
      final shadowAlpha = (math.sin(progress * math.pi) * 0.28).clamp(
        0.0,
        0.28,
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          color: palette.background,
          boxShadow: shadowAlpha > 0.005
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: shadowAlpha),
                    blurRadius: 20,
                    spreadRadius: 1,
                    offset: const Offset(6, 0),
                  ),
                ]
              : null,
        ),
        child: content,
      );
    }

    // Incoming page staying flat underneath and emerging from soft shadow.
    final dimAlpha = (delta * 0.16).clamp(0.0, 0.16);
    final scale = 0.985 + (1.0 - delta) * 0.015;
    return Transform.translate(
      offset: Offset(-delta * viewportWidth, 0),
      child: Transform.scale(
        scale: scale,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: palette.background, child: content),
            if (dimAlpha > 0.004)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: dimAlpha),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimulation(double delta, Widget content) {
    if (delta <= 0) {
      // Realistic 3D book-page leaf turning around the left binding spine
      // with dynamic paper highlight and crease shadow.
      final t = (-delta).clamp(0.0, 1.0);
      final angle = t * math.pi * 0.48;
      final curveIntensity = math.sin(t * math.pi).clamp(0.0, 1.0);

      final matrix = Matrix4.identity()
        ..setEntry(3, 2, 0.0014)
        ..rotateY(angle);

      return Transform.translate(
        offset: Offset(-delta * viewportWidth * 0.88, 0),
        child: Transform(
          alignment: Alignment.centerLeft,
          transform: matrix,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.background,
                  border: Border(
                    right: BorderSide(
                      color: palette.border.withValues(
                        alpha: (0.4 + curveIntensity * 0.6).clamp(0.0, 1.0),
                      ),
                    ),
                  ),
                  boxShadow: curveIntensity > 0.01
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: curveIntensity * 0.30,
                            ),
                            blurRadius: 24,
                            spreadRadius: 2,
                            offset: const Offset(10, 0),
                          ),
                        ]
                      : null,
                ),
                child: content,
              ),
              if (curveIntensity > 0.01)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        stops: const [0.0, 0.55, 0.86, 1.0],
                        colors: [
                          Colors.black.withValues(alpha: curveIntensity * 0.08),
                          Colors.transparent,
                          Colors.white.withValues(alpha: curveIntensity * 0.14),
                          Colors.black.withValues(alpha: curveIntensity * 0.18),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // Underneath page revealed smoothly with a sweeping cast shadow from the
    // lifting leaf above it.
    final revealShadow = (delta * 0.26).clamp(0.0, 0.26);
    final edgePos = (1.0 - delta).clamp(0.0, 1.0);
    return Transform.translate(
      offset: Offset(-delta * viewportWidth, 0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: palette.background, child: content),
          if (revealShadow > 0.005)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: [
                      0.0,
                      (edgePos * 0.85).clamp(0.0, 1.0),
                      (edgePos + 0.12).clamp(0.0, 1.0),
                      1.0,
                    ],
                    colors: [
                      Colors.black.withValues(alpha: revealShadow * 0.85),
                      Colors.black.withValues(alpha: revealShadow * 0.45),
                      Colors.transparent,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
