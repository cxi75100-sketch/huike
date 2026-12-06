import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/glass/glass_dialog.dart';
import '../../../core/glass/glass_form.dart';
import '../../../core/glass/glass_metrics.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/glass/press_physics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_style.dart';
import '../../../core/theme/glass_style_provider.dart';
import '../../../core/theme/theme_preference.dart';
import '../../../core/theme/theme_preference_provider.dart';
import '../../../core/widgets/ambient_backdrop.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppTheme.paletteOf(context);
    final preference =
        ref.watch(themePreferenceProvider).value ?? ThemePreference.system;
    final glassStyle =
        ref.watch(glassStyleProvider).value ?? GlassStyle.liuli;
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(title: const Text('设置')),
        body: Builder(
          builder: (bodyContext) => ListView(
            padding: EdgeInsets.fromLTRB(
              18,
              MediaQuery.paddingOf(bodyContext).top + 8,
              18,
              32,
            ),
            children: [
              _title(context, '课表'),
              _group(context, [
                _row(
                  context,
                  Icons.event_outlined,
                  palette.accent,
                  '学期设置',
                  '开学周一与教学周数',
                  () => context.push('/settings/semester'),
                ),
                _row(
                  context,
                  Icons.schedule_outlined,
                  const Color(0xFFFF9500),
                  '默认作息',
                  '每节课的起止时间',
                  () => context.push('/settings/bell'),
                ),
                _row(
                  context,
                  Icons.event_busy_outlined,
                  palette.danger,
                  '调休 / 停课',
                  '放假与补课日',
                  () => context.push('/settings/calendar'),
                ),
              ]),
              const SizedBox(height: 22),
              _title(context, '外观'),
              _group(context, [
                for (final choice in ThemePreference.values)
                  _choice(
                    context,
                    choice,
                    preference,
                    () =>
                        ref.read(themePreferenceProvider.notifier).set(choice),
                  ),
              ]),
              const SizedBox(height: 22),
              _title(context, '界面风格'),
              _group(context, [
                for (final style in GlassStyle.values)
                  _styleChoice(
                    context,
                    style,
                    glassStyle,
                    () => ref.read(glassStyleProvider.notifier).set(style),
                  ),
              ]),
              const SizedBox(height: 22),
              _title(context, '关于'),
              _group(context, [
                _row(
                  context,
                  Icons.info_outline_rounded,
                  const Color(0xFF30B0C7),
                  '关于汇课',
                  '版本与开源说明',
                  () => _about(context),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 0, 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.paletteOf(context).inkSecondary,
      ),
    ),
  );

  Widget _group(BuildContext context, List<Widget> rows) {
    final palette = AppTheme.paletteOf(context);
    return GlassSurface(
      radius: GlassMetrics.groupRadius,
      blurSigma: GlassMetrics.regularBlur,
      intensity: GlassIntensity.regular,
      depth: 0.75,
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0)
              Padding(
                padding: const EdgeInsets.only(left: 58),
                child: Divider(
                  height: 1,
                  thickness: 0.5,
                  color: palette.hairline.withValues(alpha: 0.8),
                ),
              ),
            rows[index],
          ],
        ],
      ),
    );
  }

  Widget _iconSquircle(BuildContext context, IconData icon, Color tintColor) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tintColor.withValues(alpha: dark ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: SizedBox(
        width: 30,
        height: 30,
        child: Icon(icon, size: 18, color: tintColor),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    IconData icon,
    Color iconTint,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      button: true,
      label: '$title，$subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: PressPhysics(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Row(
                children: [
                  _iconSquircle(context, icon, iconTint),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: palette.inkTertiary,
                  ),
                ],
              ),
            ),
          ),
          builder: (context, press, touch, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: palette.ink.withValues(
                alpha: (dark ? 0.10 : 0.05) * press,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _choice(
    BuildContext context,
    ThemePreference choice,
    ThemePreference current,
    VoidCallback onTap,
  ) {
    final (label, icon, color) = switch (choice) {
      ThemePreference.system => (
        '跟随系统',
        Icons.brightness_auto_rounded,
        const Color(0xFF5856D6),
      ),
      ThemePreference.light => (
        '日间',
        Icons.wb_sunny_outlined,
        const Color(0xFFFF9500),
      ),
      ThemePreference.dark => (
        '夜间',
        Icons.nightlight_outlined,
        const Color(0xFF5E5CE6),
      ),
    };
    return GlassSelectionRow(
      label: label,
      selected: choice == current,
      onSelected: onTap,
      grouped: true,
      leading: _iconSquircle(context, icon, color),
    );
  }

  Widget _styleChoice(
    BuildContext context,
    GlassStyle style,
    GlassStyle current,
    VoidCallback onTap,
  ) {
    final (label, icon, color) = switch (style) {
      GlassStyle.liuli => (
        '琉璃 · 立体流光',
        Icons.auto_awesome_rounded,
        const Color(0xFF0A84FF),
      ),
      GlassStyle.yunwu => (
        '云雾 · 清透克制',
        Icons.cloud_outlined,
        const Color(0xFF30B0C7),
      ),
    };
    return GlassSelectionRow(
      label: label,
      selected: style == current,
      onSelected: onTap,
      grouped: true,
      leading: _iconSquircle(context, icon, color),
    );
  }

  Future<void> _about(BuildContext context) => showGlassDialog<void>(
    context: context,
    builder: (dialogContext) => GlassDialog(
      title: const Text('汇课'),
      content: const Text(
        '多校通用本地课表。课程数据保存在设备本地；教务导入在学校官方页面完成。\n\n内置教务适配脚本的署名见 THIRD_PARTY_NOTICES。',
      ),
      actions: [
        GlassDialogAction(
          label: '知道了',
          primary: true,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}
