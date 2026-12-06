import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass/glass_motion.dart';
import '../theme/app_theme.dart';
import 'ambient_backdrop.dart';
import 'huike_brand_mark.dart';

/// 向课表树共享启动空间落位进度，只由 [LaunchReveal] 驱动。
class LaunchMotionScope extends InheritedWidget {
  const LaunchMotionScope({
    super.key,
    required this.progress,
    required super.child,
  });

  final Animation<double> progress;

  static LaunchMotionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LaunchMotionScope>();

  @override
  bool updateShouldNotify(LaunchMotionScope oldWidget) =>
      progress != oldWidget.progress;
}

/// 轻量化启动空间联动包装：只做位移/缩放绘制变换，保持子树拓扑不变，不包 Opacity。
class LaunchMotionLayer extends StatelessWidget {
  const LaunchMotionLayer({
    super.key,
    required this.child,
    this.offsetY = 0,
    this.startScale = 1,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final double offsetY;
  final double startScale;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final scope = LaunchMotionScope.maybeOf(context);
    if (scope == null) return child;
    return AnimatedBuilder(
      animation: scope.progress,
      child: child,
      builder: (context, inner) {
        final target = inner ?? const SizedBox.shrink();
        final reduced = MediaQuery.disableAnimationsOf(context);
        final t = reduced ? 1.0 : scope.progress.value.clamp(0.0, 1.0);
        final matrix = t >= 1.0
            ? Matrix4.identity()
            : (Matrix4.translationValues(0.0, offsetY * (1.0 - t), 0.0)
                ..scaleByDouble(
                  startScale + (1.0 - startScale) * t,
                  startScale + (1.0 - startScale) * t,
                  1.0,
                  1.0,
                ));
        return Transform(
          alignment: alignment,
          transform: matrix,
          child: target,
        );
      },
    );
  }
}

/// One reveal per app tree, never per route or lifecycle resume.
class LaunchReveal extends StatefulWidget {
  const LaunchReveal({super.key, required this.ready, required this.child});

  final bool ready;
  final Widget child;

  @override
  State<LaunchReveal> createState() => _LaunchRevealState();
}

class _LaunchRevealState extends State<LaunchReveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: GlassMotion.launch,
  );
  late final _spatial = CurvedAnimation(
    parent: _controller,
    curve: GlassMotion.emphasized,
  );
  late final _veil = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.62, curve: GlassMotion.enter),
  );
  late final _mark = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.68, curve: Curves.easeOutCubic),
  );
  bool _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(covariant LaunchReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _start();
  }

  void _start() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    }
    if (!widget.ready || _revealed) return;
    _revealed = true;
    if (!MediaQuery.disableAnimationsOf(context)) _controller.forward();
  }

  @override
  void dispose() {
    _mark.dispose();
    _veil.dispose();
    _spatial.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = AppTheme.paletteOf(context);
    final systemStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );

    return AmbientBackdrop(
      child: Listener(
        // The first interaction completes the decorative reveal immediately.
        // The content remains mounted and receives that same pointer event.
        onPointerDown: (_) {
          if (_revealed && _controller.value < 1) _controller.value = 1;
        },
        child: AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) {
            final reduced = MediaQuery.disableAnimationsOf(context);
            final veilProgress = !_revealed
                ? 0.0
                : reduced
                ? 1.0
                : _veil.value;
            final markValue = !_revealed
                ? 0.0
                : reduced
                ? 1.0
                : _mark.value;

            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: systemStyle,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.ready || _revealed)
                    LaunchMotionScope(
                      progress: _spatial,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  if (veilProgress < 1)
                    Positioned.fill(
                      child: AnnotatedRegion<SystemUiOverlayStyle>(
                        key: const ValueKey('launch-system-style'),
                        value: systemStyle,
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: Opacity(
                              key: const ValueKey('launch-brand-overlay'),
                              opacity: 1 - veilProgress,
                              child: ColoredBox(
                                color: palette.background,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Transform.scale(
                                      scale: 1.0 + 0.35 * markValue,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(
                                            colors: [
                                              palette.accent.withValues(
                                                alpha:
                                                    (dark ? 0.14 : 0.08) *
                                                    (1 - 0.5 * markValue),
                                              ),
                                              palette.accent.withValues(
                                                alpha: 0,
                                              ),
                                            ],
                                          ),
                                        ),
                                        child: const SizedBox(
                                          width: 280,
                                          height: 280,
                                        ),
                                      ),
                                    ),
                                    Transform.scale(
                                      scale: 1.0 + 0.14 * markValue,
                                      child: HuikeBrandMark(
                                        key: const ValueKey(
                                          'launch-brand-mark',
                                        ),
                                        size: 116,
                                        dark: dark,
                                        expand: markValue,
                                      ),
                                    ),
                                    Transform.translate(
                                      offset: Offset(0, 92 + 8 * markValue),
                                      child: Opacity(
                                        opacity: (1 - markValue * 1.4).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        child: Text(
                                          '汇课',
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 4,
                                            decoration: TextDecoration.none,
                                            color: palette.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
