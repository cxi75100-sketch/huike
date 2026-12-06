import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/school_directory_entry.dart';

const schoolDirectoryAsset = 'assets/school_directory/moe_2026.json';

/// One immutable, pre-normalized in-memory index. No network or database access.
class SchoolDirectory {
  SchoolDirectory(Iterable<SchoolDirectoryEntry> entries)
    : entries = List.unmodifiable(entries) {
    final ids = <String>{};
    final records = <String>{};
    for (final entry in this.entries) {
      if (!ids.add(entry.id) ||
          !records.add('${entry.name}|${entry.province}|${entry.kind}')) {
        throw const FormatException('Duplicate directory ID or school record');
      }
    }
    _index = this.entries.map(_SearchEntry.new).toList(growable: false);
  }

  final List<SchoolDirectoryEntry> entries;
  late final List<_SearchEntry> _index;

  factory SchoolDirectory.decode(String source) {
    final json = jsonDecode(source);
    if (json is! Map<String, dynamic> ||
        json['schemaVersion'] != 1 ||
        json['entries'] is! List ||
        json['count'] is! int) {
      throw const FormatException('Invalid directory envelope');
    }
    final rows = json['entries'] as List;
    if (rows.length != json['count']) {
      throw const FormatException('Directory count mismatch');
    }
    return SchoolDirectory(
      rows.map((row) {
        if (row is! Map<String, dynamic>) {
          throw const FormatException('Invalid directory record');
        }
        return SchoolDirectoryEntry.fromJson(row);
      }),
    );
  }

  static Future<SchoolDirectory> load({AssetBundle? bundle}) async =>
      SchoolDirectory.decode(
        await (bundle ?? rootBundle).loadString(schoolDirectoryAsset),
      );

  /// Exact name/alias/pinyin > prefix > substring > one typo > abbreviation.
  /// Ties are stable across devices: full pinyin, province, public ID.
  List<SchoolDirectoryEntry> search(
    String query, {
    int limit = 80,
    bool Function(SchoolDirectoryEntry)? include,
  }) {
    final normalized = _normalize(query);
    if (limit <= 0) return const [];
    // Avoid unbounded fuzzy work for pasted paragraphs; queries are never logged.
    if (normalized.length > 100) return const [];
    final tokens = query
        .trim()
        .split(RegExp(r'\s+'))
        .map(_normalize)
        .where((t) => t.isNotEmpty)
        .toList();
    final matches = <(_SearchEntry, int)>[];
    for (final entry in _index) {
      // Candidate filtering precedes ranking and the result limit.
      if (include != null && !include(entry.entry)) continue;
      var rank = entry.rank(normalized);
      // Supports region-qualified queries, e.g. "北京 北大" / "陕西 changan".
      if (rank == null && tokens.length > 1) {
        var sum = 0;
        var matchesAll = true;
        for (final token in tokens) {
          final tokenRank = entry.rank(token);
          if (tokenRank == null && !entry.region.contains(token)) {
            matchesAll = false;
            break;
          }
          sum += tokenRank ?? 0;
        }
        if (matchesAll) rank = sum + 2;
      }
      if (rank != null) matches.add((entry, rank));
    }
    matches.sort((a, b) {
      var result = a.$2.compareTo(b.$2);
      if (result == 0) result = a.$1.full.first.compareTo(b.$1.full.first);
      if (result == 0) {
        result = a.$1.entry.province.compareTo(b.$1.entry.province);
      }
      if (result == 0) result = a.$1.entry.id.compareTo(b.$1.entry.id);
      return result;
    });
    return matches.take(limit).map((m) => m.$1.entry).toList(growable: false);
  }
}

String _normalize(String input) => input
    .toLowerCase()
    .replaceAll('ü', 'v')
    .replaceAll(RegExp(r'[\s\-\x27·（）()]'), '')
    .replaceAll('u:', 'v');

class _SearchEntry {
  _SearchEntry(this.entry)
    : name = _normalize(entry.name),
      aliases = entry.aliases.map(_normalize).toList(growable: false),
      full = entry.pinyin.map(_normalize).toList(growable: false),
      initials = entry.initials.map(_normalize).toList(growable: false),
      region = _normalize('${entry.province}${entry.city}');

  final SchoolDirectoryEntry entry;
  final String name;
  final List<String> aliases;
  final List<String> full;
  final List<String> initials;
  final String region;

  int? rank(String query) {
    if (query.isEmpty) return 0;
    if (name == query) return 0;
    if (aliases.contains(query)) return 10;
    if (full.contains(query) || initials.contains(query)) return 20;
    final keys = [name, ...aliases, ...full, ...initials];
    if (keys.any((key) => key.startsWith(query))) return 30;
    if (keys.any((key) => key.contains(query))) return 40;
    final chinese = RegExp(r'^[\u3400-\u9fff]+$').hasMatch(query);
    if ((chinese && query.length >= 2) || (!chinese && query.length >= 4)) {
      int? gap;
      for (final key in keys) {
        final candidate = _subsequenceGap(query, key);
        if (candidate != null && (gap == null || candidate < gap)) {
          gap = candidate;
        }
      }
      if (gap != null) return 60 + gap;
    }
    // Bounded edit distance is a last resort, so short acronyms stay precise.
    if (query.length >= (chinese ? 3 : 5) &&
        [name, ...aliases, ...full].any((key) => _oneEdit(query, key))) {
      return 50;
    }
    return null;
  }
}

int? _subsequenceGap(String query, String key) {
  int? best;
  for (var start = 0; start < key.length; start++) {
    if (key[start] != query[0]) continue;
    var index = 1;
    var end = start + 1;
    while (end < key.length && index < query.length) {
      if (key[end] == query[index]) index++;
      end++;
    }
    if (index == query.length) {
      final gap = end - start - query.length;
      if (best == null || gap < best) best = gap;
    }
  }
  return best;
}

bool _oneEdit(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0;
  var j = 0;
  var edits = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
    } else {
      if (++edits > 1) return false;
      if (a.length >= b.length) i++;
      if (b.length >= a.length) j++;
    }
  }
  return edits + (a.length - i) + (b.length - j) <= 1;
}

final schoolDirectoryProvider = FutureProvider<SchoolDirectory>(
  (ref) => SchoolDirectory.load(),
  // A fixed asset cannot heal through automatic retry; expose manual fallback.
  retry: (_, _) => null,
);
