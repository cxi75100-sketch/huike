import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/school_endpoint_entry.dart';
import 'login_url_policy.dart';
import 'school_directory.dart';

const schoolEndpointDirectoryAsset = 'assets/school_endpoints/catalog.json';

/// Reviewed official source host pins. Never inferred from names or edu strings.
/// Direct official service hosts are pinned alongside source page hosts.
const Map<String, Set<String>> schoolEndpointTrustedSourceHosts = {
  'moe:4111010001': {'dean.pku.edu.cn', 'elective.pku.edu.cn'},
  'moe:4111010033': {'bkjw.cuc.edu.cn', 'jwc.cuc.edu.cn'},
  'moe:4121010141': {'jxgl.dlut.edu.cn', 'teach.dlut.edu.cn'},
  'moe:4122010183': {'cas.jlu.edu.cn', 'jwc.jlu.edu.cn'},
  'moe:4132010292': {'jwc.cczu.edu.cn', 'jwcas.cczu.edu.cn'},
  'moe:4132010316': {'jsxsd.cpu.edu.cn', 'jwc.cpu.edu.cn', 'jwxt.cpu.edu.cn'},
  'moe:4136010421': {
    'jwc.jxufe.edu.cn',
    'jwxt.jxufe.edu.cn',
    'xk.jxufe.edu.cn',
  },
  'moe:4136013421': {'jwc.ncpu.edu.cn'},
  'moe:4137010425': {'jwc.upc.edu.cn', 'jwxt.upc.edu.cn'},
  'moe:4142012309': {'jwc.wsyu.edu.cn', 'syjw.wsyu.edu.cn'},
  'moe:4144011113': {
    'jwxt.szpu.edu.cn',
    'www.szpu.edu.cn',
    'xbkjwxt.szpu.edu.cn',
  },
  'moe:4151012767': {'jwc.dzvtc.edu.cn', 'jwmis.dzvtc.edu.cn'},
  'moe:4161010698': {'jwc.xjtu.edu.cn', 'jwxt.xjtu.edu.cn', 'xkfw.xjtu.edu.cn'},
};

/// Strict asset ingestion only. Login still invokes the shared checkLoginUrl.
/// Unicode domains must be encoded as ASCII IDNA/punycode by the data curator.
Uri checkEndpointUrl(String raw) {
  if (raw != raw.trim() ||
      RegExp(r'^[^:]+://[^/?#]*@').hasMatch(raw) ||
      RegExp(r'[\x00-\x20\x7f\\]').hasMatch(raw) ||
      RegExp(
        r'%(?:0[0-9a-f]|1[0-9a-f]|20|7f)',
        caseSensitive: false,
      ).hasMatch(raw) ||
      RegExp(r'%(?![0-9a-fA-F]{2})').hasMatch(raw)) {
    throw const FormatException('Invalid endpoint URL characters');
  }
  final check = checkLoginUrl(raw, required: true);
  final uri = check.uri;
  if (!check.ok ||
      uri == null ||
      uri.userInfo.isNotEmpty ||
      uri.authority.contains('@') ||
      !uri.hasAuthority ||
      uri.fragment.isNotEmpty) {
    throw const FormatException('Invalid endpoint URL');
  }
  final host = uri.host.toLowerCase();
  if (host.length > 253 ||
      host.split('.').length < 2 ||
      host
          .split('.')
          .any(
            (label) =>
                label.isEmpty ||
                label.length > 63 ||
                !RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$').hasMatch(label),
          ) ||
      (RegExp(r'^\d+(?:\.\d+){3}$').hasMatch(host) &&
          raw != 'http://218.204.129.252:8088/jwglxt')) {
    throw const FormatException('Invalid endpoint host');
  }
  try {
    if (uri.port < 1 || uri.port > 65535) {
      throw const FormatException('Invalid endpoint port');
    }
  } on FormatException {
    throw const FormatException('Invalid endpoint port');
  }
  return uri;
}

/// Immutable exact-public-ID index with no network or user-database writes.
class SchoolEndpointDirectory {
  SchoolEndpointDirectory(
    Iterable<SchoolEndpointEntry> entries, {
    required Set<String> directoryIds,
    Map<String, Set<String>> trustedSourceHosts =
        schoolEndpointTrustedSourceHosts,
    DateTime? now,
  }) : entries = List.unmodifiable(entries.map(_freezeEntry)),
       _now = now ?? DateTime.now().toUtc(),
       _testClock = now {
    final ids = <String>{};
    final records = <String>{};
    final grouped = <String, List<SchoolEndpointEntry>>{};
    for (final entry in this.entries) {
      if (!RegExp(r'^[a-z0-9][a-z0-9._:-]{0,127}$')
              .hasMatch(entry.endpointId) ||
          !ids.add(entry.endpointId) ||
          !RegExp(r'^moe:\d{10}$').hasMatch(entry.directoryId) ||
          !directoryIds.contains(entry.directoryId)) {
        throw const FormatException('Invalid or duplicate endpoint identity');
      }
      final target = checkEndpointUrl(entry.url);
      final source = checkEndpointUrl(entry.sourceUrl);
      if (!records.add('${entry.directoryId}|${target.toString()}')) {
        throw const FormatException('Conflicting duplicate endpoint URL');
      }
      if (entry.displayName.trim().isEmpty ||
          entry.lastCheckedAt.isAfter(_now) ||
          (entry.verifiedAt?.isAfter(entry.lastCheckedAt) ?? false)) {
        throw const FormatException('Invalid endpoint name or chronology');
      }
      if ((entry.status == SchoolEndpointStatus.unknown &&
              entry.verifiedAt != null) ||
          (entry.sourceType == SchoolEndpointSourceType.withdrawn &&
              entry.status != SchoolEndpointStatus.revoked)) {
        throw const FormatException('Conflicting endpoint status');
      }
      if (entry.status == SchoolEndpointStatus.verified) {
        final official = trustedSourceHosts[entry.directoryId] ?? const {};
        if (entry.verifiedAt == null ||
            !official.contains(source.host.toLowerCase()) ||
            source.scheme != 'https' ||
            !const {
              'officialPageLink',
              'officialDocumentUrl',
            }.contains(entry.evidence.method) ||
            checkEndpointUrl(entry.evidence.publishedUrl) != target ||
            !const {
              SchoolEndpointSourceType.officialDirect,
              SchoolEndpointSourceType.officialLinked,
            }.contains(entry.sourceType) ||
            (entry.sourceType == SchoolEndpointSourceType.officialDirect &&
                !official.contains(target.host.toLowerCase())) ||
            (entry.sourceType == SchoolEndpointSourceType.officialLinked &&
                entry.evidence.relation.trim().isEmpty)) {
          throw const FormatException(
            'Insufficient official endpoint evidence',
          );
        }
      }
      grouped.putIfAbsent(entry.directoryId, () => []).add(entry);
    }
    _bySchool = Map.unmodifiable(
      grouped.map(
        (key, value) =>
            MapEntry(key, List<SchoolEndpointEntry>.unmodifiable(value)),
      ),
    );
  }

  final List<SchoolEndpointEntry> entries;
  final DateTime _now;
  final DateTime? _testClock;
  late final Map<String, List<SchoolEndpointEntry>> _bySchool;

  List<SchoolEndpointEntry> entriesFor(String directoryId) =>
      _bySchool[directoryId] ?? const [];

  List<SchoolEndpointEntry> recommendedFor(String directoryId) {
    final now = _testClock ?? DateTime.now().toUtc();
    return List.unmodifiable(
      entriesFor(directoryId).where(
        (entry) =>
            entry.status == SchoolEndpointStatus.verified &&
            entry.evidence.sourceAvailable &&
            now.difference(entry.verifiedAt!).inDays < 365 &&
            now.difference(entry.lastCheckedAt).inDays < 365,
      ),
    );
  }

  factory SchoolEndpointDirectory.decode(
    String source, {
    required Set<String> directoryIds,
    Map<String, Set<String>> trustedSourceHosts =
        schoolEndpointTrustedSourceHosts,
    DateTime? now,
  }) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['schemaVersion'] != 1 ||
        decoded['entries'] is! List ||
        decoded['count'] is! int ||
        decoded['integrity'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid endpoint directory envelope');
    }
    final clock = now ?? DateTime.now().toUtc();
    endpointDate(endpointString(decoded, 'generatedAt'));
    if (endpointDate(decoded['generatedAt'] as String).isAfter(clock) ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}\.\d+$')
            .hasMatch(endpointString(decoded, 'datasetVersion'))) {
      throw const FormatException('Invalid endpoint dataset version or date');
    }
    endpointDate(
      '${(decoded['datasetVersion'] as String).substring(0, 10)}'
      'T00:00:00.000Z',
    );
    endpointString(decoded, 'sourceDescription');
    final rows = decoded['entries'] as List;
    final integrity = decoded['integrity'] as Map<String, dynamic>;
    if (rows.length != decoded['count'] ||
        integrity['algorithm'] != 'fnv1a32-canonical-json' ||
        integrity['value'] != endpointIntegrity(rows)) {
      throw const FormatException('Endpoint directory integrity mismatch');
    }
    return SchoolEndpointDirectory(
      rows.map((row) {
        if (row is! Map<String, dynamic>) {
          throw const FormatException('Invalid endpoint record');
        }
        return SchoolEndpointEntry.fromJson(row);
      }),
      directoryIds: directoryIds,
      trustedSourceHosts: trustedSourceHosts,
      now: now,
    );
  }

  static Future<SchoolEndpointDirectory> load({
    required Set<String> directoryIds,
    AssetBundle? bundle,
  }) async => SchoolEndpointDirectory.decode(
    await (bundle ?? rootBundle).loadString(schoolEndpointDirectoryAsset),
    directoryIds: directoryIds,
  );
}

SchoolEndpointEntry _freezeEntry(SchoolEndpointEntry entry) =>
    SchoolEndpointEntry(
      endpointId: entry.endpointId,
      directoryId: entry.directoryId,
      url: entry.url,
      displayName: entry.displayName,
      sourceUrl: entry.sourceUrl,
      sourceType: entry.sourceType,
      verifiedAt: entry.verifiedAt,
      lastCheckedAt: entry.lastCheckedAt,
      status: entry.status,
      accessNotes: List.unmodifiable(entry.accessNotes),
      evidence: entry.evidence,
    );

/// Detects accidental asset corruption; NOT authentication or trust proof.
/// Keys are sorted recursively before UTF-8 encoding; array order is preserved.
String endpointIntegrity(Object? rows) {
  Object? canonical(Object? value) {
    if (value is Map<String, dynamic>) {
      final keys = value.keys.toList()..sort();
      return {for (final key in keys) key: canonical(value[key])};
    }
    if (value is List) return value.map(canonical).toList();
    return value;
  }

  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(jsonEncode(canonical(rows)))) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

final schoolEndpointDirectoryProvider = FutureProvider<SchoolEndpointDirectory>(
  (ref) async {
    final schools = await ref.watch(schoolDirectoryProvider.future);
    return SchoolEndpointDirectory.load(
      directoryIds: schools.entries.map((e) => e.id).toSet(),
    );
  },
  retry: (_, _) => null,
);
