import 'package:material_ui/material_ui.dart';

import '../design_tokens.dart';

/// Smooth iOS-inspired fade + gentle horizontal slide page transition that
/// automatically respects Reduce Motion (`MediaQuery.disableAnimations`).
class FadeSlidePageRoute<T> extends PageRouteBuilder<T> {
  FadeSlidePageRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: DesignTokens.motionStandard,
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (MediaQuery.of(context).disableAnimations) {
            return child;
          }
          final curved = CurvedAnimation(
            parent: animation,
            curve: DesignTokens.motionCurve,
            reverseCurve: Curves.easeInCubic,
          );
          final slide = Tween<Offset>(
            begin: const Offset(0.05, 0),
            end: Offset.zero,
          ).animate(curved);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(position: slide, child: child),
          );
        },
      );
}

/// Subtle tactile press-scale feedback (0.975) for cards and interactive book tiles.
class PressScaleCard extends StatefulWidget {
  const PressScaleCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = DesignTokens.radiusCard,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;

  @override
  State<PressScaleCard> createState() => _PressScaleCardState();
}

class _PressScaleCardState extends State<PressScaleCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableMotion = MediaQuery.of(context).disableAnimations;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: (_pressed && !disableMotion) ? 0.975 : 1.0,
        duration: disableMotion ? Duration.zero : DesignTokens.motionFast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Subtle entrance animation (fade + 10px rise) for cards and list rows,
/// degrading cleanly to immediate display when Reduce Motion is active.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) {
      return child;
    }
    final clampedIndex = index.clamp(0, 6);
    final duration = Duration(milliseconds: 220 + clampedIndex * 45);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: DesignTokens.motionCurve,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 10),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
