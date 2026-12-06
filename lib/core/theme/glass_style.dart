import 'package:flutter/widgets.dart';

/// 液态玻璃界面风格：
/// - [liuli]「琉璃」（默认）：丝绸光瀑背景 + 弧面月牙反光与极光内折射，层次立体。
/// - [yunwu]「云雾」：清透单道丝褶背景 + 纯粹微染色液态玻璃卡片，安静克制。
enum GlassStyle { liuli, yunwu }

GlassStyle glassStyleFromString(String? value) => switch (value) {
  'yunwu' => GlassStyle.yunwu,
  _ => GlassStyle.liuli,
};

String glassStyleToString(GlassStyle style) => switch (style) {
  GlassStyle.liuli => 'liuli',
  GlassStyle.yunwu => 'yunwu',
};

/// Shares the active [GlassStyle] down the widget tree without requiring
/// Riverpod in low-level glass painters or standalone widget tests.
class GlassStyleScope extends InheritedWidget {
  const GlassStyleScope({
    super.key,
    required this.style,
    required super.child,
  });

  final GlassStyle style;

  static GlassStyle of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<GlassStyleScope>()
          ?.style ??
      GlassStyle.liuli;

  @override
  bool updateShouldNotify(covariant GlassStyleScope oldWidget) =>
      oldWidget.style != style;
}
