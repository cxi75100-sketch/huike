import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../models/school_profile.dart';
import '../models/school_directory_entry.dart';

/// Optional identity binding in existing settings, not a school-table migration.
/// Old local IDs, URLs, semesters and courses remain authoritative on-device.
class SchoolDirectorySelection {
  SchoolDirectorySelection(this._db);
  final AppDatabase _db;

  static String bindingKey(String localSchoolId) =>
      'school_directory:$localSchoolId';

  Future<void> bind(String localSchoolId, SchoolDirectoryEntry entry) async {
    final school = await (_db.select(
      _db.schools,
    )..where((t) => t.id.equals(localSchoolId))).getSingleOrNull();
    if (school == null || school.displayName != entry.name) {
      throw StateError('Directory binding requires the selected local school');
    }
    await _db.setSetting(bindingKey(localSchoolId), entry.id);
  }

  /// Read only; picker cancellation has no effects. Never use a fuzzy name to
  /// choose a local profile. Ambiguous legacy names require a new explicit form.
  Future<SchoolProfile?> findExisting(SchoolDirectoryEntry entry) async {
    final rows = await _db.select(_db.schools).get();
    final bound = <SchoolProfile>[];
    final legacy = <SchoolProfile>[];
    for (final row in rows) {
      final binding = await _db.settingValue(bindingKey(row.id));
      if (binding == entry.id) bound.add(row.toModel());
      if (binding.isEmpty && row.displayName == entry.name) {
        legacy.add(row.toModel());
      }
    }
    if (bound.length == 1) return bound.single;
    if (bound.isNotEmpty) return null;
    return legacy.length == 1 ? legacy.single : null;
  }
}

final schoolDirectorySelectionProvider = Provider<SchoolDirectorySelection>(
  (ref) => SchoolDirectorySelection(ref.watch(databaseProvider)),
);
