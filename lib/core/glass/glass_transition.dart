import 'package:flutter/material.dart';

import 'glass_metrics.dart';
import 'glass_motion.dart';

/// Paint-only transition for ordinary pages/overlays. The content subtree is
/// retained across frames; incoming glides smoothly while an optional
/// [secondaryAnimation] softly recedes the underlying page for layered depth.
class GlassTransition extends StatefulWidget {
  const GlassTransition({
    super.key,
    required this.animation,
    this.secondaryAnimation,
    required this.child,
    this.travel = GlassMetrics.pageTravel,
    this.startScale = 1.0,
  });

  final Animation<double> animation;
  final Animation<double>? secondaryAnimation;
  final Widget child;
  final double travel;
  final double startScale;

  @override
  State<GlassTransition> createState() => _GlassTransitionState();
}

class _GlassTransitionState extends State<GlassTransition> {
  late CurvedAnimation _motion;
  CurvedAnimation? _secondaryMotion;

  void _attach() {
    _motion = CurvedAnimation(
      parent: widget.animation,
      curve: GlassMotion.emphasized,
      reverseCurve: GlassMotion.exit,
    );
    _secondaryMotion = widget.secondaryAnimation == null
        ? null
        : CurvedAnimation(
            parent: widget.secondaryAnimation!,
            curve: GlassMotion.enter,
            reverseCurve: GlassMotion.exit,
          );
  }

  void _detach() {
    _motion.dispose();
    _secondaryMotion?.dispose();
    _secondaryMotion = null;
  }

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(covariant GlassTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _detach();
      _attach();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final listenable = _secondaryMotion == null
        ? _motion
        : Listenable.merge([_motion, _secondaryMotion!]);

    return AnimatedBuilder(
      animation: listenable,
      child: widget.child,
      builder: (context, child) {
        // CurvedAnimation latches its direction across an interrupted push/pop,
        // so reversing halfway cannot jump to a different curve value.
        final value = _motion.value.clamp(0.0, 1.0);
        final secondary = (_secondaryMotion?.value ?? 0.0).clamp(0.0, 1.0);

        final incomingScale = reduced || widget.startScale == 1.0
            ? 1.0
            : widget.startScale + (1.0 - widget.startScale) * value;
        final recedeScale = reduced ? 1.0 : 1.0 - 0.026 * secondary;
        final scale = incomingScale * recedeScale;
        final opacity = (value * (reduced ? 1.0 : 1.0 - 0.08 * secondary))
            .clamp(0.0, 1.0);

        return Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: Transform.translate(
              offset: Offset(0, reduced ? 0 : widget.travel * (1 - value)),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Applies only to explicitly opted-in ordinary snackbar callers. Import's
/// feedback and session logic are outside the general motion audit.
AnimationStyle glassSnackBarStyle(BuildContext context) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return AnimationStyle(
    duration: reduced ? Duration.zero : GlassMotion.snackEnter,
    reverseDuration: reduced ? Duration.zero : GlassMotion.snackExit,
  );
}
