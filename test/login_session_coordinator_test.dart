import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/import/models/import_target.dart';
import 'package:huike_timetable/features/import/services/import_session.dart';
import 'package:huike_timetable/features/import/services/login_session_coordinator.dart';

const target = ImportTarget(localSchoolId: 'school-a', semesterId: 'term-a');
const raw = '[{"name":"合成课程","day":1,"startSection":1,"weeks":[1]}]';

void main() {
  late LoginSessionCoordinator coordinator;
  setUp(() => coordinator = LoginSessionCoordinator());

  test('普通close等待原生ACK，新view barrier直到ACK才释放', () async {
    final old = coordinator.create(target: target);
    final pending = Completer<void>();
    final close = coordinator.close(old, () => pending.future);
    coordinator.create(target: target);
    var released = false;
    final barrier = coordinator.waitForRecovery().then((_) => released = true);
    await Future<void>.delayed(Duration.zero);
    expect(released, isFalse);
    pending.complete();
    await close;
    await barrier;
    expect(released, isTrue);
  });

  test('原生close失败后新任务不能绕过失败门禁', () async {
    final old = coordinator.create(target: target);
    await expectLater(
      coordinator.close(old, () => throw StateError('synthetic')),
      throwsStateError,
    );
    final next = coordinator.create(target: target);
    expect(coordinator.owns(next), isTrue);
    expect(coordinator.recoveryInProgress, isTrue);
    await expectLater(coordinator.waitForRecovery(), throwsStateError);
  });

  test('原生重登收尾 barrier 阻止新 view 加载，失权任务不能再启动重登', () async {
    final old = coordinator.create(target: target);
    final pending = Completer<void>();
    final recovery = coordinator.recover(old, () => pending.future);
    final next = coordinator.create(target: target);
    var released = false;
    final barrier = coordinator.waitForRecovery().then((_) => released = true);
    await Future<void>.delayed(Duration.zero);
    expect(released, isFalse);
    expect(coordinator.recoveryInProgress, isTrue);
    await expectLater(
      coordinator.recover(old, () async {}),
      throwsA(isA<ImportTargetUnavailable>()),
    );
    pending.complete();
    await recovery;
    await barrier;
    expect(released, isTrue);
    expect(coordinator.owns(next), isTrue);
  });

  test('目标仅绑定一次，缺目标不能解析', () {
    final task = coordinator.create();
    expect(coordinator.beginParse(task), isNull);
    expect(coordinator.bindTarget(task, target), isTrue);
    expect(
      coordinator.bindTarget(
        task,
        const ImportTarget(localSchoolId: 'b', semesterId: 'b'),
      ),
      isFalse,
    );
    expect(task.target, same(target));
  });

  test('同任务解析 single flight，旧租约不能结束新解析', () {
    final task = coordinator.create(target: target);
    final first = coordinator.beginParse(task)!;
    expect(coordinator.beginParse(task), isNull);
    coordinator.endParse(task, first);
    final second = coordinator.beginParse(task)!;
    coordinator.endParse(task, first, preview: true);
    expect(coordinator.ownsParse(task, second), isTrue);
    expect(task.phase, LoginTaskPhase.parsing);
  });

  test('新任务创建立即撤销旧任务与其解析', () {
    final old = coordinator.create(target: target);
    final lease = coordinator.beginParse(old)!;
    final next = coordinator.create(target: target);
    expect(coordinator.owns(old), isFalse);
    expect(coordinator.ownsParse(old, lease), isFalse);
    expect(coordinator.beginParse(old), isNull);
    expect(coordinator.owns(next), isTrue);
    coordinator.cancel(old);
    expect(coordinator.owns(next), isTrue);
  });

  test('取消是终态，拒绝解析/完成/写入', () {
    final task = coordinator.create(target: target);
    coordinator.cancel(task);
    coordinator.cancel(task);
    expect(coordinator.beginParse(task), isNull);
    expect(coordinator.beginWrite(task), isFalse);
    expect(coordinator.complete(task), isFalse);
  });

  test('只有预览能写入；写入排斥解析与重复提交，失败可重试', () {
    final task = coordinator.create(target: target);
    expect(coordinator.beginWrite(task), isFalse);
    final lease = coordinator.beginParse(task)!;
    expect(coordinator.complete(task), isFalse);
    coordinator.endParse(task, lease, preview: true);
    expect(coordinator.beginWrite(task), isTrue);
    expect(coordinator.beginWrite(task), isFalse);
    expect(coordinator.beginParse(task), isNull);
    coordinator.writeFailed(task);
    expect(coordinator.beginWrite(task), isTrue);
    expect(coordinator.complete(task), isTrue);
    expect(coordinator.owns(task), isFalse);
    expect(coordinator.complete(task), isFalse);
  });

  test('close 立即撤销且共享 Future，清理仅执行一次', () async {
    final task = coordinator.create(target: target);
    var calls = 0;
    final close = coordinator.close(task, () => calls++);
    expect(coordinator.owns(task), isFalse);
    expect(calls, 0);
    expect(coordinator.close(task, () => calls++), same(close));
    await close;
    expect(calls, 1);
    expect(task.phase, LoginTaskPhase.closed);
  });

  test('close Future 等待既有异步清理结束，不把排队当完成', () async {
    final task = coordinator.create(target: target);
    final pending = Completer<void>();
    var completed = false;
    final close = coordinator.close(task, () => pending.future);
    final result = close.then((_) => completed = true);
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    pending.complete();
    await result;
    expect(completed, isTrue);
  });

  test('旧页延后 close/reset/complete/diagnostics 不污染新会话', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final session = container.read(importSessionProvider.notifier);
    final old = coordinator.create(target: target);
    session.startTask(old);
    final close = coordinator.close(old, () => session.clearTask(old));
    final next = coordinator.create(target: target);
    session.startTask(next);
    session.beginAttempt(
      task: next,
      attemptId: 'new',
      adapterId: 'synthetic',
      familyId: 'synthetic',
      tokenRequired: true,
    );
    session.stageCourses(raw, task: next, attemptId: 'new');
    final snapshot = container.read(importSessionProvider);
    session.reset(task: old);
    session.complete(task: old, attemptId: 'new');
    session.setDiagnostics([], task: old);
    session.startTask(old);
    await close;
    expect(container.read(importSessionProvider), same(snapshot));
  });

  test('旧 attempt 的三类保存与完成均被拒绝，目标跨尝试保留', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final session = container.read(importSessionProvider.notifier);
    final task = coordinator.create(target: target);
    session.startTask(task);
    session.beginAttempt(
      task: task,
      attemptId: 'one',
      adapterId: 'x',
      familyId: 'x',
      tokenRequired: true,
    );
    session.reset(task: task);
    session.beginAttempt(
      task: task,
      attemptId: 'two',
      adapterId: 'x',
      familyId: 'x',
      tokenRequired: true,
    );
    expect(session.stageCourses(raw, task: task, attemptId: 'one'), isFalse);
    expect(session.stageTimeSlots('[]', task: task, attemptId: 'one'), isFalse);
    expect(session.stageConfig('{}', task: task, attemptId: 'one'), isFalse);
    session.complete(task: task, attemptId: 'one');
    expect(container.read(importSessionProvider).completed, isFalse);
    expect(container.read(importSessionProvider).target, same(target));
    expect(session.stageCourses(raw, task: task, attemptId: 'two'), isTrue);
  });

  test('绑定任务拒绝无所有权操作，保留无任务旧桥单元契约', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final session = container.read(importSessionProvider.notifier);
    expect(session.stageCourses(raw), isTrue);
    session.reset();
    final task = coordinator.create(target: target);
    session.startTask(task);
    session.beginAttempt(
      task: task,
      attemptId: 'one',
      adapterId: 'x',
      familyId: 'x',
      tokenRequired: true,
    );
    final snapshot = container.read(importSessionProvider);
    expect(session.stageCourses(raw, attemptId: 'one'), isFalse);
    session.beginAttempt(
      attemptId: 'bad',
      adapterId: 'x',
      familyId: 'x',
      tokenRequired: false,
    );
    session.reset();
    expect(container.read(importSessionProvider), same(snapshot));
  });

  test('取消任务即使仍有内存快照也不能接收迟到数据', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final task = coordinator.create(target: target);
    final session = container.read(importSessionProvider.notifier)
      ..startTask(task);
    coordinator.cancel(task);
    expect(session.stageCourses(raw, task: task), isFalse);
    session.complete(task: task);
    expect(container.read(importSessionProvider).normalized, isNull);
  });
}
