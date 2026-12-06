/// 本地导入目标快照；生命周期内不跟随当前学校或学期变化。
class ImportTarget {
  const ImportTarget({required this.localSchoolId, required this.semesterId});

  final String localSchoolId;
  final String semesterId;
}

/// 固定目标已失效或本次任务已被撤销。不得输出数据库或认证内容。
class ImportTargetUnavailable implements Exception {
  const ImportTargetUnavailable();

  @override
  String toString() => 'Import target unavailable';
}
