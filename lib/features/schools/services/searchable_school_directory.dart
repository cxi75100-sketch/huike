import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/school_directory_entry.dart';
import 'school_directory.dart';
import 'school_endpoint_directory.dart';

/// Public picker only. The complete identity index and local profiles remain
/// independent. Re-evaluate recommendation age on every search, not at load time.
class SearchableSchoolDirectory {
  const SearchableSchoolDirectory(this.schools, this.endpoints);

  final SchoolDirectory schools;
  final SchoolEndpointDirectory endpoints;

  List<SchoolDirectoryEntry> search(String query, {int limit = 80}) =>
      schools.search(
        query,
        limit: limit,
        include: (entry) => endpoints.recommendedFor(entry.id).isNotEmpty,
      );
}

final searchableSchoolDirectoryProvider =
    FutureProvider<SearchableSchoolDirectory>((ref) async {
      final schools = await ref.watch(schoolDirectoryProvider.future);
      final endpoints = await ref.watch(schoolEndpointDirectoryProvider.future);
      return SearchableSchoolDirectory(schools, endpoints);
    }, retry: (_, _) => null);
