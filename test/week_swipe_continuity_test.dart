import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/timetable/widgets/week_swipe.dart';

class _MountedPage extends StatefulWidget {
  const _MountedPage(this.label, this.onMount);
  final String label;
  final VoidCallback onMount;
  @override
  State<_MountedPage> createState() => _MountedPageState();
}

class _MountedPageState extends State<_MountedPage> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => Center(child: Text(widget.label));
}

void main() {
  testWidgets(
    'first drag reuses prepared pages and keeps idle semantics single',
    (tester) async {
      final state = WeekSwipeState();
      var mounts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeekSwipePager(
              state: state,
              onCommit: (_) {},
              previous: _MountedPage('previous', () => mounts++),
              page: _MountedPage('current', () => mounts++),
              next: _MountedPage('next', () => mounts++),
            ),
          ),
        ),
      );
      expect(mounts, 3);
      expect(find.text('previous'), findsNothing);
      expect(find.text('next'), findsNothing);
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(WeekSwipePager)),
      );
      await drag.moveBy(const Offset(-90, 0));
      await tester.pump();
      await drag.moveBy(const Offset(-20, 0));
      await tester.pump();
      expect(state.offset, lessThan(0));
      expect(mounts, 3);
      expect(find.text('previous'), findsNothing);
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(state.offset, 0);
      expect(mounts, 3);
    },
  );

  for (final scenario in ['arrows', 'rebound', 'boundary', 'cancel']) {
    testWidgets('week animation preserves navigation: $scenario', (
      tester,
    ) async {
      final state = WeekSwipeState();
      var week = 2;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => WeekSwipePager(
                state: state,
                previous: week > 1 ? const Text('previous') : null,
                page: Text('week $week'),
                next: week < 4 ? const Text('next') : null,
                onCommit: (direction) => update(() => week += direction),
              ),
            ),
          ),
        ),
      );
      if (scenario == 'rebound') {
        final drag = await tester.startGesture(
          tester.getCenter(find.byType(WeekSwipePager)),
        );
        await drag.moveBy(const Offset(-75, 0));
        await tester.pump();
        await drag.cancel();
        await tester.pump(const Duration(milliseconds: 16));
        state.step(1);
        await tester.pumpAndSettle();
        expect(week, 3);
      } else {
        state.step(1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(week, 2);
        expect(state.offset, lessThan(0));
        if (scenario == 'arrows') {
          state.step(1);
          await tester.pumpAndSettle();
          expect(week, 4);
        } else if (scenario == 'boundary') {
          for (var i = 0; i < 5; i++) {
            state.step(1);
          }
          await tester.pumpAndSettle();
          expect(week, 4);
          state.step(-1);
          await tester.pumpAndSettle();
          expect(week, 3);
        } else {
          state.step(1);
          state.cancel();
          await tester.pumpAndSettle();
          expect(week, 2);
          expect(state.offset, 0);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
