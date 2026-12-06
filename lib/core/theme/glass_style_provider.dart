import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database_provider.dart';
import 'glass_style.dart';

const _glassStyleKey = 'glass_style';

class GlassStyleController extends AsyncNotifier<GlassStyle> {
  @override
  Future<GlassStyle> build() async {
    final db = ref.watch(databaseProvider);
    final value = await db.settingValue(_glassStyleKey);
    return glassStyleFromString(value);
  }

  Future<void> set(GlassStyle style) async {
    final db = ref.watch(databaseProvider);
    await db.setSetting(_glassStyleKey, glassStyleToString(style));
    state = AsyncData(style);
  }
}

final glassStyleProvider =
    AsyncNotifierProvider<GlassStyleController, GlassStyle>(
      GlassStyleController.new,
    );
