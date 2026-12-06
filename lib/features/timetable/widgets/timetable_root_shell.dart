import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/glass/glass_metrics.dart';
import '../../../core/glass/glass_motion.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/launch_reveal.dart';
import 'week_swipe.dart';

/// Root-only geometry; this overlay does not resize the Weekly viewport.
abstract final class RootSwitcherLayout {
  static const height = 64.0;
  static const gap = GlassMetrics.controlRadius;
  static const fabLift = height + gap;
}

/// Share one motion timeline and hide root chrome behind inline previews.
class RootSwitcherScope extends InheritedWidget {
  const RootSwitcherScope({
    super.key,
    required this.progress,
    required this.previewVisible,
    required super.child,
  });

  final Animation<double> progress;
  final ValueNotifier<bool> previewVisible;

  static RootSwitcherScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RootSwitcherScope>();

  @override
  bool updateShouldNotify(RootSwitcherScope oldWidget) =>
      progress != oldWidget.progress ||
      previewVisible != oldWidget.previewVisible;
}

class TimetableRootShell extends StatefulWidget {
  const TimetableRootShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  State<TimetableRootShell> createState() => _TimetableRootShellState();
}

class _TimetableRootShellState extends State<TimetableRootShell>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    value: widget.navigationShell.currentIndex.toDouble(),
    duration: GlassMotion.slow,
  );
  final _previewVisible = ValueNotifier(false);
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant TimetableRootShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging) _move();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dragging) _move();
  }

  void _move({double velocity = 0}) {
    final target = widget.navigationShell.currentIndex.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = target;
    } else if ((_progress.value - target).abs() > 0.0005) {
      if (velocity.abs() > 0.05) {
        _progress
          ..stop()
          ..animateWith(
            SpringSimulation(
              GlassMotion.weekSpring,
              _progress.value,
              target,
              velocity,
            ),
          ).then((_) {
            if (mounted && !_dragging) _progress.value = target;
          });
      } else {
        _progress.animateTo(
          target,
          duration: GlassMotion.slow,
          curve: GlassMotion.emphasized,
        );
      }
    }
  }

  void _select(int index, {double velocity = 0}) {
    if (index == widget.navigationShell.currentIndex) {
      _move(velocity: velocity);
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    widget.navigationShell.goBranch(index);
    if (velocity.abs() > 0.05) {
      _move(velocity: velocity);
    }
  }

  void _handleDragStart() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _dragging = true;
    _progress.stop();
  }

  void _handleDragUpdate(double deltaProgress) {
    if (!_dragging) return;
    _progress.value = (_progress.value + deltaProgress).clamp(0.0, 1.0);
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _move();
  }

  void _handleDragEnd(int targetIndex, double velocityProgress) {
    _dragging = false;
    _select(targetIndex, velocity: velocityProgress);
  }

  @override
  void dispose() {
    _previewVisible.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RootSwitcherScope(
    progress: _progress,
    previewVisible: _previewVisible,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.navigationShell,
        AnimatedBuilder(
          animation: Listenable.merge([
            _previewVisible,
            GoRouter.of(context).routerDelegate,
          ]),
          child: _FloatingSwitcher(
            progress: _progress,
            onSelect: _select,
            onDragStart: _handleDragStart,
            onDragUpdate: _handleDragUpdate,
            onDragEnd: _handleDragEnd,
            onDragCancel: _handleDragCancel,
          ),
          builder: (context, child) {
            final path = GoRouter.of(context).routerDelegate.state.uri.path;
            return Positioned(
              left: GlassMetrics.controlRadius,
              right: GlassMetrics.controlRadius,
              bottom:
                  MediaQuery.viewPaddingOf(context).bottom +
                  RootSwitcherLayout.gap,
              child: Offstage(
                offstage:
                    _previewVisible.value || (path != '/' && path != '/today'),
                child: Center(
                  child: LaunchMotionLayer(
                    key: const ValueKey('root-switcher-launch'),
                    offsetY: 16,
                    child: child!,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}

/// Both branch navigators remain mounted; only their paint and input change.
class RetainedTimetablePages extends StatelessWidget {
  const RetainedTimetablePages({
    super.key,
    required this.children,
    required this.index,
  });
  final List<Widget> children;
  final int index;

  @override
  Widget build(BuildContext context) {
    final progress = RootSwitcherScope.maybeOf(context)!.progress;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          AnimatedBuilder(
            animation: progress,
            child: HeroMode(
              enabled: i == index,
              child: RepaintBoundary(child: children[i]),
            ),
            builder: (context, child) {
              final raw = progress.value.clamp(0.0, 1.0);
              final opacity = i == 0 ? 1 - raw : raw;
              final reduced = MediaQuery.disableAnimationsOf(context);
              final scale = reduced ? 1.0 : 0.986 + 0.014 * opacity;
              return Offstage(
                offstage: opacity == 0,
                child: TickerMode(
                  enabled: i == index,
                  child: ExcludeFocus(
                    excluding: i != index,
                    child: ExcludeSemantics(
                      excluding: i != index,
                      child: IgnorePointer(
                        ignoring: i != index,
                        child: Opacity(
                          opacity: opacity,
                          child: Transform.translate(
                            offset: Offset(
                              reduced
                                  ? 0
                                  : GlassMetrics.pageTravel *
                                        (i == 0 ? raw : raw - 1),
                              0,
                            ),
                            child: Transform.scale(scale: scale, child: child),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _FloatingSwitcher extends StatefulWidget {
  const _FloatingSwitcher({
    required this.progress,
    required this.onSelect,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });
  final Animation<double> progress;
  final ValueChanged<int> onSelect;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final void Function(int targetIndex, double velocityProgress) onDragEnd;
  final VoidCallback onDragCancel;

  @override
  State<_FloatingSwitcher> createState() => _FloatingSwitcherState();
}

class _FloatingSwitcherState extends State<_FloatingSwitcher> {
  Animation<double> get progress => widget.progress;
  ValueChanged<int> get onSelect => widget.onSelect;
  double _dragPixels = 0;
  bool _dragActive = false;
  int? _pointer;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final shell = context.findAncestorWidgetOfExactType<TimetableRootShell>()!;
    final selected = shell.navigationShell.currentIndex;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(272.0, constraints.maxWidth);
        final cell = (width - 12) / 2;
        return Listener(
          onPointerDown: (event) => _pointer ??= event.pointer,
          onPointerUp: (event) {
            if (_pointer == event.pointer) _pointer = null;
          },
          onPointerCancel: (event) {
            if (_pointer != event.pointer) return;
            _pointer = null;
            if (_dragActive) {
              _dragActive = false;
              widget.onDragCancel();
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              _dragPixels = 0;
              _dragActive = true;
              widget.onDragStart();
            },
            onHorizontalDragUpdate: (details) {
              if (!_dragActive) return;
              final delta = details.primaryDelta ?? 0;
              _dragPixels += delta;
              if (cell > 0) widget.onDragUpdate(delta / cell);
            },
            onHorizontalDragCancel: () {
              if (!_dragActive) return;
              _dragActive = false;
              widget.onDragCancel();
            },
            onHorizontalDragEnd: (details) {
              if (!_dragActive) return;
              _dragActive = false;
              final velocity = details.primaryVelocity ?? 0;
              final direction = weekSwipeTarget(
                dragPixels: _dragPixels,
                velocityPx: velocity,
                width: width,
              );
              final target = direction != 0
                  ? (direction > 0 ? 1 : 0)
                  : (progress.value >= 0.5 ? 1 : 0);
              final velocityProgress = cell > 0 ? velocity / cell : 0.0;
              widget.onDragEnd(target, velocityProgress);
            },
            child: SizedBox(
              key: const ValueKey('root-switcher'),
              width: width,
              height: RootSwitcherLayout.height,
              child: GlassSurface(
                radius: RootSwitcherLayout.height / 2,
                intensity: GlassIntensity.regular,
                blurSigma: 24,
                depth: 1.25,
                padding: const EdgeInsets.all(6),
                child: AnimatedBuilder(
                  animation: progress,
                  child: RepaintBoundary(
                    child: SizedBox(
                      key: const ValueKey('root-active-capsule'),
                      width: cell,
                      height: RootSwitcherLayout.height - 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: dark
                                ? [
                                    Colors.white.withValues(alpha: 0.22),
                                    Colors.white.withValues(alpha: 0.11),
                                    palette.accent.withValues(alpha: 0.14),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: 0.96),
                                    Colors.white.withValues(alpha: 0.84),
                                  ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: dark ? 0.30 : 0.94,
                            ),
                            width: 0.9,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: dark
                                  ? palette.accent.withValues(alpha: 0.16)
                                  : Colors.black.withValues(alpha: 0.08),
                              blurRadius: dark ? 14 : 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  builder: (context, capsule) {
                    final t = progress.value.clamp(0.0, 1.0);
                    final wave = reduced ? 0.0 : math.sin(math.pi * t);
                    final stretchX = 1.0 + 0.055 * wave;
                    final stretchY = 1.0 - 0.025 * wave;
                    return Stack(
                      children: [
                        Transform.translate(
                          offset: Offset(cell * t, 0),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.diagonal3Values(
                              stretchX,
                              stretchY,
                              1,
                            ),
                            child: capsule,
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < 2; i++)
                              Expanded(
                                child: Semantics(
                                  selected: i == selected,
                                  button: true,
                                  label: i == 0 ? '今日' : '周课表',
                                  child: Tooltip(
                                    message: i == 0 ? '今日课程' : '周课表',
                                    child: GestureDetector(
                                      key: ValueKey(
                                        i == 0
                                            ? 'root-tab-today'
                                            : 'root-tab-weekly',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => onSelect(i),
                                      child: ExcludeSemantics(
                                        child: SizedBox(
                                          height: RootSwitcherLayout.height - 12,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                i == 0
                                                    ? Icons.today_rounded
                                                    : Icons
                                                          .calendar_view_week_rounded,
                                                size: 20,
                                                color: Color.lerp(
                                                  palette.inkSecondary,
                                                  dark
                                                      ? palette.ink
                                                      : palette.accent,
                                                  i == 0 ? 1 - t : t,
                                                ),
                                              ),
                                              const SizedBox(width: 7),
                                              Text(
                                                i == 0 ? '今日' : '周课表',
                                                style: TextStyle(
                                                  inherit: false,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color.lerp(
                                                    palette.inkSecondary,
                                                    dark
                                                        ? palette.ink
                                                        : palette.accent,
                                                    i == 0 ? 1 - t : t,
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
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
