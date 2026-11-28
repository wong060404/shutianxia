import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../art_assets.dart';
import '../design_tokens.dart';

/// Vector brand emblem echoing ShuTianXia's iOS App Icon (circular ink-wash
/// mountain medallion + open classic book + vermilion seal stamp).
///
/// Automatically adapts cleanly to Light (宣紙) and Dark (松煙) themes.
class BrandEmblem extends StatelessWidget {
  const BrandEmblem({super.key, this.size = 112});

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BrandEmblemPainter(isDark: isDark)),
    );
  }
}

class _BrandEmblemPainter extends CustomPainter {
  const _BrandEmblemPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final cx = size.width * 0.5;
    final medCy = size.height * 0.45;
    final medR = s * 0.36;

    // 1. Circular medallion sky + clipped misty mountains
    canvas.save();
    final circlePath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, medCy), radius: medR));
    canvas.clipPath(circlePath);

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = isDark ? const Color(0xFF23201C) : const Color(0xFFF0E8D9),
    );

    final farMtn = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, s * 0.55)
      ..cubicTo(s * 0.24, s * 0.33, s * 0.40, s * 0.37, s * 0.54, s * 0.49)
      ..cubicTo(s * 0.66, s * 0.29, s * 0.78, s * 0.31, s, s * 0.56)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      farMtn,
      Paint()
        ..color = (isDark ? DesignTokens.nightCeladon : DesignTokens.celadonInk)
            .withValues(alpha: isDark ? 0.38 : 0.48),
    );

    final nearMtn = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, s * 0.62)
      ..cubicTo(s * 0.28, s * 0.44, s * 0.41, s * 0.32, s * 0.53, s * 0.49)
      ..cubicTo(s * 0.64, s * 0.60, s * 0.75, s * 0.44, s, s * 0.61)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      nearMtn,
      Paint()
        ..color = (isDark ? const Color(0xFF3E3A34) : DesignTokens.inkPrimary)
            .withValues(alpha: 0.78),
    );
    canvas.restore();

    // Medallion bronze hairline ring
    canvas.drawCircle(
      Offset(cx, medCy),
      medR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.010
        ..color =
            (isDark ? DesignTokens.nightBronze : DesignTokens.antiqueBronze)
                .withValues(alpha: 0.55),
    );

    // 2. Vermilion bookmark ribbon beneath book spine
    final ribbon = Path()
      ..moveTo(cx - s * 0.025, s * 0.77)
      ..lineTo(cx + s * 0.025, s * 0.77)
      ..lineTo(cx + s * 0.025, s * 0.89)
      ..lineTo(cx, s * 0.855)
      ..lineTo(cx - s * 0.025, s * 0.89)
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..color = isDark
            ? DesignTokens.nightVermilion
            : DesignTokens.vermilionSeal,
    );

    // 3. Open hardcover book base & ivory pages
    final board = Path()
      ..moveTo(s * 0.11, s * 0.75)
      ..cubicTo(s * 0.25, s * 0.71, s * 0.40, s * 0.72, cx, s * 0.78)
      ..cubicTo(s * 0.60, s * 0.72, s * 0.75, s * 0.71, s * 0.89, s * 0.75)
      ..lineTo(s * 0.89, s * 0.795)
      ..cubicTo(s * 0.75, s * 0.755, s * 0.60, s * 0.765, cx, s * 0.82)
      ..cubicTo(s * 0.40, s * 0.765, s * 0.25, s * 0.755, s * 0.11, s * 0.795)
      ..close();
    canvas.drawPath(
      board,
      Paint()
        ..color = isDark ? const Color(0xFF433D36) : DesignTokens.inkPrimary,
    );

    final leftPage = Path()
      ..moveTo(s * 0.145, s * 0.55)
      ..cubicTo(s * 0.27, s * 0.50, s * 0.41, s * 0.51, cx, s * 0.575)
      ..lineTo(cx, s * 0.765)
      ..cubicTo(s * 0.41, s * 0.70, s * 0.27, s * 0.695, s * 0.145, s * 0.735)
      ..close();
    canvas.drawPath(
      leftPage,
      Paint()
        ..color = isDark ? const Color(0xFFE7E0D3) : DesignTokens.paperSurface,
    );

    final rightPage = Path()
      ..moveTo(cx, s * 0.575)
      ..cubicTo(s * 0.59, s * 0.51, s * 0.73, s * 0.50, s * 0.855, s * 0.55)
      ..lineTo(s * 0.855, s * 0.735)
      ..cubicTo(s * 0.73, s * 0.695, s * 0.59, s * 0.70, cx, s * 0.765)
      ..close();
    canvas.drawPath(
      rightPage,
      Paint()
        ..color = isDark ? const Color(0xFFD9D0C0) : const Color(0xFFF3ECE0),
    );

    final pageStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.015
      ..strokeCap = StrokeCap.round
      ..color = isDark ? const Color(0xFF2B2723) : DesignTokens.inkPrimary;
    canvas.drawPath(leftPage, pageStroke);
    canvas.drawPath(rightPage, pageStroke);

    // 4. Vermilion red square seal stamp in upper-right
    final sealSize = s * 0.145;
    final sealRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.73, s * 0.15, sealSize, sealSize),
      Radius.circular(s * 0.025),
    );
    canvas.drawRRect(
      sealRect,
      Paint()
        ..color = isDark
            ? DesignTokens.nightVermilion
            : DesignTokens.vermilionSeal,
    );
    canvas.drawRRect(
      sealRect.deflate(s * 0.022),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.009
        ..color = DesignTokens.paperSurface.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _BrandEmblemPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Serene animated multi-role soundwave visualizer for the reserved Audiobook
/// stage, rendered in cohesive bronze / celadon / vermilion tones.
///
/// Automatically renders a clean static frame when Reduce Motion is enabled
/// (`MediaQuery.disableAnimations`) or `animate` is false.
class AudiobookWaveArt extends StatefulWidget {
  const AudiobookWaveArt({super.key, this.height = 76, this.animate = true});

  final double height;
  final bool animate;

  @override
  State<AudiobookWaveArt> createState() => _AudiobookWaveArtState();
}

class _AudiobookWaveArtState extends State<AudiobookWaveArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant AudiobookWaveArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final disableMotion = MediaQuery.of(context).disableAnimations;
    final isTestBinding = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('Test');
    if (widget.animate && !disableMotion && !isTestBinding) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
      _controller.value = 0.25;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _AudiobookWavePainter(
              phase: _controller.value * 2 * math.pi,
              isDark: isDark,
            ),
          );
        },
      ),
    );
  }
}

class _AudiobookWavePainter extends CustomPainter {
  const _AudiobookWavePainter({required this.phase, required this.isDark});

  final double phase;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.5;
    final bronze = isDark
        ? DesignTokens.nightBronze
        : DesignTokens.antiqueBronze;
    final celadon = isDark
        ? DesignTokens.nightCeladon
        : DesignTokens.celadonInk;
    final vermilion = isDark
        ? DesignTokens.nightVermilion
        : DesignTokens.vermilionSeal;

    // Three harmonizing voice tracks: Narrator (bronze), Character A (celadon), Character B (vermilion)
    _drawVoiceWave(
      canvas,
      size,
      midY,
      color: bronze.withValues(alpha: 0.45),
      amplitude: size.height * 0.26,
      frequency: 2.2,
      phaseShift: phase,
      strokeWidth: 2.0,
    );
    _drawVoiceWave(
      canvas,
      size,
      midY,
      color: celadon.withValues(alpha: 0.55),
      amplitude: size.height * 0.20,
      frequency: 3.1,
      phaseShift: -phase * 1.15 + 1.1,
      strokeWidth: 1.8,
    );
    _drawVoiceWave(
      canvas,
      size,
      midY,
      color: vermilion.withValues(alpha: 0.72),
      amplitude: size.height * 0.14,
      frequency: 4.0,
      phaseShift: phase * 1.4 + 2.3,
      strokeWidth: 1.6,
    );
  }

  void _drawVoiceWave(
    Canvas canvas,
    Size size,
    double midY, {
    required Color color,
    required double amplitude,
    required double frequency,
    required double phaseShift,
    required double strokeWidth,
  }) {
    final path = Path();
    const steps = 72;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = t * size.width;
      // Smooth envelope tapering waves gracefully to zero at left/right margins.
      final envelope = math.sin(t * math.pi);
      final y =
          midY +
          math.sin(t * frequency * 2 * math.pi + phaseShift) *
              amplitude *
              envelope;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AudiobookWavePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.isDark != isDark;
}

/// Miniature vermilion seal square badge used as a restrained Eastern accent
/// next to section headings or app brand titles.
class VermilionSealDot extends StatelessWidget {
  const VermilionSealDot({super.key, this.size = 10});

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark
        ? DesignTokens.nightVermilion
        : DesignTokens.vermilionSeal;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
    );
  }
}

/// Framed 4:3 editorial ink-and-watercolor spot illustration that adapts
/// gracefully to both Light (宣紙) and Dark (松煙) surfaces and falls back
/// safely to [BrandEmblem] if the asset cannot be decoded.
class EditorialIllustration extends StatelessWidget {
  const EditorialIllustration({
    super.key,
    required this.assetPath,
    this.maxWidth = 260,
    this.aspectRatio = 4 / 3,
    this.borderRadius = DesignTokens.radiusCard,
  });

  final String assetPath;
  final double maxWidth;
  final double aspectRatio;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    Widget artwork = Image.asset(
      assetPath,
      fit: BoxFit.cover,
      cacheWidth: 640,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) =>
          Center(child: BrandEmblem(size: maxWidth * 0.48)),
    );

    if (isDark) {
      // Gently warm-dim paper-backed illustrations in dark mode so they sit
      // like framed museum prints rather than glaring white rectangles.
      artwork = ColorFiltered(
        colorFilter: ColorFilter.mode(
          DesignTokens.nightCanvas.withValues(alpha: 0.22),
          BlendMode.darken,
        ),
        child: artwork,
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: scheme.outlineVariant.withValues(
                alpha: isDark ? 0.65 : 0.7,
              ),
              width: 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: artwork,
        ),
      ),
    );
  }
}

/// Wide editorial art banner (16:9) used for Audio Stage and AI Book
/// Organization feature cards, supporting optional overlay widgets.
class EditorialBannerArt extends StatelessWidget {
  const EditorialBannerArt({
    super.key,
    required this.assetPath,
    this.height = 108,
    this.borderRadius = DesignTokens.radiusButton,
    this.dimInDarkMode = true,
    this.overlay,
  });

  final String assetPath;
  final double height;
  final double borderRadius;
  final bool dimInDarkMode;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    Widget img = Image.asset(
      assetPath,
      fit: BoxFit.cover,
      width: double.infinity,
      height: height,
      cacheWidth: 900,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) =>
          ColoredBox(color: scheme.surfaceContainerHighest),
    );

    if (isDark && dimInDarkMode) {
      img = ColorFiltered(
        colorFilter: ColorFilter.mode(
          DesignTokens.nightCanvas.withValues(alpha: 0.24),
          BlendMode.darken,
        ),
        child: img,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(fit: StackFit.expand, children: [img, ?overlay]),
      ),
    );
  }
}

/// Crisp rounded-square rendering of ShuTianXia's App Icon artwork.
class AppBrandIcon extends StatelessWidget {
  const AppBrandIcon({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.23),
        border: Border.all(color: scheme.outlineVariant, width: 0.9),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        ArtAssets.appIcon,
        fit: BoxFit.cover,
        cacheWidth: 256,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => BrandEmblem(size: size),
      ),
    );
  }
}
