import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/glass/glass_motion.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/glass/press_physics.dart';
import '../../../core/theme/app_theme.dart';

/// Floating circular liquid glass orb that opens a compact glass action menu
/// using paint-only scale/translate/fade transitions (zero per-frame layout).
class LiquidAddButton extends StatefulWidget {
  const LiquidAddButton({
    super.key,
    required this.onPressed,
    required this.scrolling,
    this.onImport,
    this.onAddEvent,
  });

  final VoidCallback onPressed;
  final VoidCallback? onImport;
  final VoidCallback? onAddEvent;
  final ValueListenable<bool> scrolling;

  @override
  State<LiquidAddButton> createState() => _LiquidAddButtonState();
}

class _LiquidAddButtonState extends State<LiquidAddButton>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: GlassMotion.menu,
    reverseDuration: GlassMotion.standard,
  );
  late final CurvedAnimation _motion = CurvedAnimation(
    parent: _progress,
    curve: GlassMotion.emphasized,
    reverseCurve: GlassMotion.exit,
  );

  @override
  void dispose() {
    _motion.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _setExpanded(bool value) {
    setState(() => _expanded = value);
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = value ? 1 : 0;
    } else if (value) {
      _progress.forward();
    } else {
      _progress.reverse();
    }
  }

  void _select(VoidCallback? action) {
    _setExpanded(false);
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ValueListenableBuilder<bool>(
      valueListenable: widget.scrolling,
      builder: (context, scrolling, child) => AnimatedOpacity(
        duration: reduced ? Duration.zero : GlassMotion.fast,
        curve: GlassMotion.enter,
        opacity: scrolling && !_expanded ? 0.82 : 1,
        child: child,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnimatedBuilder(
            animation: _motion,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassSurface(
                radius: 22,
                intensity: GlassIntensity.prominent,
                blurSigma: 24,
                depth: 1.9,
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _entry(
                      '添加课程',
                      Icons.add_circle_outline_rounded,
                      () => _select(widget.onPressed),
                    ),
                    SizedBox(
                      width: 164,
                      child: Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 46,
                        endIndent: 10,
                        color: palette.hairline.withValues(alpha: 0.7),
                      ),
                    ),
                    _entry(
                      '导入课表',
                      Icons.download_rounded,
                      () => _select(widget.onImport),
                    ),
                    SizedBox(
                      width: 164,
                      child: Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 46,
                        endIndent: 10,
                        color: palette.hairline.withValues(alpha: 0.7),
                      ),
                    ),
                    _entry(
                      '添加事件',
                      Icons.event_available_outlined,
                      () => _select(widget.onAddEvent),
                    ),
                  ],
                ),
              ),
            ),
            builder: (context, child) {
              final t = _motion.value.clamp(0.0, 1.0);
              return Offstage(
                offstage: _progress.isDismissed,
                child: IgnorePointer(
                  ignoring: !_expanded,
                  child: Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, reduced ? 0 : 14 * (1 - t)),
                      child: Transform.scale(
                        alignment: Alignment.bottomRight,
                        scale: reduced ? 1.0 : 0.90 + 0.10 * t,
                        child: child,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          GlassSurface(
            interactive: true,
            onTap: () {
              _setExpanded(!_expanded);
              if (_expanded) HapticFeedback.selectionClick();
            },
            radius: 27,
            intensity: GlassIntensity.prominent,
            blurSigma: 24,
            depth: 1.6,
            tint: palette.accent.withValues(alpha: _expanded ? 0.18 : 0.10),
            semanticLabel: _expanded ? '关闭添加菜单' : '打开添加菜单',
            child: SizedBox(
              width: 54,
              height: 54,
              child: Center(
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, child) {
                    final angle = reduced
                        ? (_expanded ? math.pi / 4 : 0.0)
                        : _motion.value * (math.pi / 4);
                    return Transform.rotate(angle: angle, child: child);
                  },
                  child: Icon(
                    Icons.add_rounded,
                    size: 26,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entry(String label, IconData icon, VoidCallback onTap) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: PressPhysics(
          onTap: onTap,
          child: SizedBox(
            width: 164,
            height: 46,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(icon, size: 17, color: palette.accent),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
          builder: (context, press, touch, child) => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: palette.ink.withValues(alpha: (dark ? 0.12 : 0.05) * press),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
