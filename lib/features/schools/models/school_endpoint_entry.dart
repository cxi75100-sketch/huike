/// Source verification is independent of network access, login and import support.
enum SchoolEndpointStatus { verified, unknown, revoked }

enum SchoolEndpointSourceType {
  officialDirect,
  officialLinked,
  candidate,
  withdrawn,
}

class SchoolEndpointEvidence {
  const SchoolEndpointEvidence({
    required this.method,
    required this.publishedUrl,
    required this.relation,
    required this.sourceAvailable,
  });

  final String method;
  final String publishedUrl;
  final String relation;
  final bool sourceAvailable;

  factory SchoolEndpointEvidence.fromJson(Map<String, dynamic> json) {
    if (json['sourceAvailable'] is! bool) {
      throw const FormatException('Invalid source availability');
    }
    return SchoolEndpointEvidence(
      method: endpointString(json, 'method'),
      publishedUrl: endpointString(json, 'publishedUrl', allowEmpty: true),
      relation: endpointString(json, 'relation', allowEmpty: true),
      sourceAvailable: json['sourceAvailable'] as bool,
    );
  }
}

class SchoolEndpointEntry {
  const SchoolEndpointEntry({
    required this.endpointId,
    required this.directoryId,
    required this.url,
    required this.displayName,
    required this.sourceUrl,
    required this.sourceType,
    required this.verifiedAt,
    required this.lastCheckedAt,
    required this.status,
    required this.accessNotes,
    required this.evidence,
  });

  final String endpointId;
  final String directoryId;
  final String url;
  final String displayName;
  final String sourceUrl;
  final SchoolEndpointSourceType sourceType;
  final DateTime? verifiedAt;
  final DateTime lastCheckedAt;
  final SchoolEndpointStatus status;
  final List<String> accessNotes;
  final SchoolEndpointEvidence evidence;

  factory SchoolEndpointEntry.fromJson(Map<String, dynamic> json) {
    final evidence = json['evidence'];
    final notes = json['accessNotes'];
    if (evidence is! Map<String, dynamic> ||
        notes is! List ||
        notes.any((e) => e is! String || e.trim().isEmpty)) {
      throw const FormatException('Invalid endpoint evidence or notes');
    }
    T enumeration<T extends Enum>(String key, List<T> values) {
      final name = endpointString(json, key);
      return values.firstWhere(
        (e) => e.name == name,
        orElse: () => throw FormatException('Invalid endpoint $key'),
      );
    }

    final verified = json['verifiedAt'];
    if (!json.containsKey('verifiedAt') ||
        (verified != null && verified is! String)) {
      throw const FormatException('Invalid verification date');
    }
    return SchoolEndpointEntry(
      endpointId: endpointString(json, 'endpointId'),
      directoryId: endpointString(json, 'directoryId'),
      url: endpointString(json, 'url'),
      displayName: endpointString(json, 'displayName'),
      sourceUrl: endpointString(json, 'sourceUrl'),
      sourceType: enumeration('sourceType', SchoolEndpointSourceType.values),
      verifiedAt: verified == null ? null : endpointDate(verified as String),
      lastCheckedAt: endpointDate(endpointString(json, 'lastCheckedAt')),
      status: enumeration('status', SchoolEndpointStatus.values),
      accessNotes: List.unmodifiable(notes.cast<String>()),
      evidence: SchoolEndpointEvidence.fromJson(evidence),
    );
  }
}

String endpointString(
  Map<String, dynamic> json,
  String key, {
  bool allowEmpty = false,
}) {
  final value = json[key];
  if (value is! String ||
      value != value.trim() ||
      (!allowEmpty && value.isEmpty)) {
    throw FormatException('Invalid endpoint field: $key');
  }
  return value;
}

DateTime endpointDate(String value) {
  // Require UTC and canonical calendar values; DateTime.parse normalizes overflow.
  final date = DateTime.tryParse(value);
  if (date == null ||
      !value.endsWith('Z') ||
      !date.isUtc ||
      date.toIso8601String() != value) {
    throw const FormatException('Invalid endpoint UTC date');
  }
  return date;
}
