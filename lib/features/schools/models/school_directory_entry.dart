/// Public identity from the MOE list. Never a local SchoolProfile or login proof.
class SchoolDirectoryEntry {
  const SchoolDirectoryEntry({
    required this.id,
    required this.officialCode,
    required this.name,
    required this.province,
    required this.city,
    required this.kind,
    required this.level,
    required this.authority,
    required this.remarks,
    required this.aliases,
    required this.pinyin,
    required this.initials,
  });

  final String id;
  final String officialCode;
  final String name;
  final String province;
  // The adult-school attachment does not contain a city; do not infer one.
  final String city;
  final String kind;
  final String level;
  final String authority;
  final String remarks;
  final List<String> aliases;
  final List<String> pinyin;
  final List<String> initials;

  String get regionLabel =>
      city.isEmpty || city == province ? province : '$province · $city';

  factory SchoolDirectoryEntry.fromJson(Map<String, dynamic> json) {
    String string(String key, {bool allowEmpty = false}) {
      final value = json[key];
      if (value is! String || (!allowEmpty && value.trim().isEmpty)) {
        throw FormatException('Invalid directory field: $key');
      }
      return value;
    }

    List<String> strings(String key, {bool allowEmpty = false}) {
      final value = json[key];
      if (value is! List ||
          (!allowEmpty && value.isEmpty) ||
          value.any((e) => e is! String || e.trim().isEmpty)) {
        throw FormatException('Invalid directory index: $key');
      }
      return List<String>.unmodifiable(value.cast<String>());
    }

    final code = string('officialCode');
    final id = string('id');
    final kind = string('kind');
    final level = string('level');
    if (!RegExp(r'^\d{10}$').hasMatch(code) ||
        id != 'moe:$code' ||
        !const ['ordinary', 'adult'].contains(kind) ||
        (kind == 'ordinary' && !const ['本科', '专科'].contains(level)) ||
        (kind == 'adult' && level != '成人')) {
      throw const FormatException('Invalid directory identity or category');
    }
    return SchoolDirectoryEntry(
      id: id,
      officialCode: code,
      name: string('name'),
      province: string('province'),
      city: string('city', allowEmpty: kind == 'adult'),
      kind: kind,
      level: level,
      authority: string('authority'),
      remarks: string('remarks', allowEmpty: true),
      aliases: strings('aliases', allowEmpty: true),
      pinyin: strings('pinyin'),
      initials: strings('initials'),
    );
  }
}
