import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/import_target.dart';
import '../../../core/database/app_database.dart';
import '../../schools/providers/school_providers.dart';

import 'package:drift/drift.dart' show OrderingTerm;

/// 按同一数据库快照读取指定本地学校的当前学期；失败不猜测目标。
Future<ImportTarget?> captureImportTarget(
  AppDatabase db,
  String schoolId,
) async {
  try {
    return await db.transaction(() async {
      final school = await (db.select(
        db.schools,
      )..where((t) => t.id.equals(schoolId))).getSingleOrNull();
      if (school == null) return null;
      final selected =
          await (db.select(db.settings)
                ..where((t) => t.key.equals(activeSemesterKey(schoolId))))
              .getSingleOrNull();
      final semesters =
          await (db.select(db.semesters)
                ..where((t) => t.schoolId.equals(schoolId))
                ..orderBy([(t) => OrderingTerm.desc(t.firstWeekMondayIso)]))
              .get();
      if (semesters.isEmpty) return null;
      final semester =
          semesters.where((s) => s.id == selected?.value).firstOrNull ??
          semesters.first;
      return ImportTarget(localSchoolId: schoolId, semesterId: semester.id);
    });
  } catch (_) {
    return null;
  }
}

enum LoginTaskPhase {
  preparing,
  ready,
  parsing,
  preview,
  writing,
  completed,
  cancelled,
  closed,
}

/// 身份由对象本身决定，不复用旧页面的序号。仅协调器能变更生命周期。
class LoginTask {
  LoginTask._();

  ImportTarget? _target;
  ImportTarget? get target => _target;
  LoginTaskPhase _phase = LoginTaskPhase.preparing;
  LoginTaskPhase get phase => _phase;
  Object? _parse;
  Future<void>? _close;
}

/// 仅内存所有权；不操作 Cookie、WebStorage 或原生 Profile。
class LoginSessionCoordinator {
  LoginTask? _current;
  Future<void>? _recovery;
  final Set<Future<void>> _closing = {};
  bool _closeFailed = false;
  bool get recoveryInProgress =>
      _recovery != null || _closing.isNotEmpty || _closeFailed;
  bool isCurrent(LoginTask task) => identical(_current, task);

  Future<void> waitForRecovery() async {
    while (recoveryInProgress) {
      if (_closeFailed) throw StateError('native_close_unconfirmed');
      final recovery = _recovery;
      if (recovery != null) await recovery;
      if (_closing.isNotEmpty) await Future.wait(_closing.toList());
    }
  }

  /// Existing origin-scoped native cleanup must settle before a new view loads.
  Future<T> recover<T>(LoginTask task, Future<T> Function() operation) async {
    if (!owns(task) || recoveryInProgress) {
      throw const ImportTargetUnavailable();
    }
    final done = Completer<void>();
    _recovery = done.future;
    try {
      return await operation();
    } finally {
      _recovery = null;
      done.complete();
    }
  }

  LoginTask create({ImportTarget? target}) {
    final previous = _current;
    if (previous != null) cancel(previous);
    final task = LoginTask._();
    _current = task;
    if (target != null) bindTarget(task, target);
    return task;
  }

  bool owns(LoginTask task) =>
      identical(_current, task) &&
      task.phase != LoginTaskPhase.cancelled &&
      task.phase != LoginTaskPhase.completed &&
      task.phase != LoginTaskPhase.closed;

  bool bindTarget(LoginTask task, ImportTarget target) {
    if (!owns(task) || task.phase != LoginTaskPhase.preparing) return false;
    task._target = target;
    task._phase = LoginTaskPhase.ready;
    return true;
  }

  Object? beginParse(LoginTask task) {
    if (!owns(task) ||
        task._parse != null ||
        (task.phase != LoginTaskPhase.ready &&
            task.phase != LoginTaskPhase.preview)) {
      return null;
    }
    task._phase = LoginTaskPhase.parsing;
    return task._parse = Object();
  }

  bool ownsParse(LoginTask task, Object lease) =>
      owns(task) &&
      identical(task._parse, lease) &&
      task.phase == LoginTaskPhase.parsing;

  void endParse(LoginTask task, Object lease, {bool preview = false}) {
    if (!ownsParse(task, lease)) return;
    task._parse = null;
    task._phase = preview ? LoginTaskPhase.preview : LoginTaskPhase.ready;
  }

  bool beginWrite(LoginTask task) {
    if (!owns(task) ||
        task.phase != LoginTaskPhase.preview ||
        task._parse != null) {
      return false;
    }
    task._phase = LoginTaskPhase.writing;
    return true;
  }

  bool ownsWrite(LoginTask task) =>
      owns(task) && task.phase == LoginTaskPhase.writing;

  void writeFailed(LoginTask task) {
    if (ownsWrite(task)) task._phase = LoginTaskPhase.preview;
  }

  bool complete(LoginTask task) {
    if (!ownsWrite(task)) return false;
    task._phase = LoginTaskPhase.completed;
    return true;
  }

  void cancel(LoginTask task) {
    if (!owns(task)) return;
    task._parse = null;
    task._phase = LoginTaskPhase.cancelled;
  }

  /// 立即撤销所有权，延后内存清理。重复关闭共享同一个 Future。
  Future<void> close(
    LoginTask task,
    FutureOr<void> Function() clearOwnedSession,
  ) {
    final existing = task._close;
    if (existing != null) return existing;
    cancel(task);
    task._phase = LoginTaskPhase.closed;
    late final Future<void> closing;
    closing = Future<void>.microtask(clearOwnedSession).then(
      (_) {
        _closing.remove(closing);
      },
      onError: (Object error, StackTrace stack) {
        _closeFailed = true;
        _closing.remove(closing);
        Error.throwWithStackTrace(error, stack);
      },
    );
    _closing.add(closing);
    return task._close = closing;
  }
}

final loginSessionCoordinatorProvider = Provider<LoginSessionCoordinator>(
  (ref) => LoginSessionCoordinator(),
);
