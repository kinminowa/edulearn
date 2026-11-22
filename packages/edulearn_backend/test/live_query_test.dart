import 'dart:async';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'coalesces events during a fetch and reads the committed value again',
    () async {
      final changes = StreamController<void>();
      final first = Completer<int>();
      final values = <int>[];
      var calls = 0;
      final done = Completer<void>();
      final sub =
          liveQuery<int>(
            changes: changes.stream,
            fetch: () async {
              calls++;
              return calls == 1 ? first.future : 42;
            },
          ).listen((value) {
            values.add(value);
            if (values.length == 2) done.complete();
          });
      changes.add(null);
      changes.add(null);
      await Future<void>.delayed(Duration.zero);
      first.complete(1);
      await done.future.timeout(const Duration(seconds: 2));
      expect(values, [1, 42]);
      expect(calls, 2);
      await sub.cancel();
      changes.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(calls, 2);
      await changes.close();
    },
  );

  test('poll recovers after a failed fetch without resubscribing', () async {
    final changes = StreamController<void>();
    var calls = 0;
    final errors = <Object>[];
    final recovered = Completer<int>();
    final sub =
        liveQuery<int>(
          changes: changes.stream,
          interval: const Duration(milliseconds: 20),
          fetch: () async {
            if (++calls == 1) throw StateError('offline');
            return 7;
          },
        ).listen((v) {
          if (!recovered.isCompleted) recovered.complete(v);
        }, onError: errors.add);
    expect(await recovered.future.timeout(const Duration(seconds: 2)), 7);
    expect(errors, hasLength(1));
    await sub.cancel();
    final stoppedCalls = calls;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(calls, stoppedCalls);
    await changes.close();
  });

  test('the safety-net poll pauses while hidden and catches up on resume', () async {
    var visible = false, calls = 0;
    final resumed = StreamController<void>();
    final sub = liveQuery<int>(
      changes: const Stream<void>.empty(),
      fetch: () async => ++calls,
      interval: const Duration(milliseconds: 20),
      shouldPoll: () => visible,
      resumed: resumed.stream,
    ).listen((_) {});
    // Waits for a condition instead of fixed delays, so a busy machine cannot fail the test.
    Future<void> until(bool Function() done) async {
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (!done() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }
    await until(() => calls >= 1);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(calls, 1, reason: 'only the initial read while hidden');
    resumed.add(null); // still hidden, so only the resume signal can cause this read
    await until(() => calls >= 2);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(calls, 2, reason: 'resume refreshes once; polling stays paused while hidden');
    visible = true;
    await until(() => calls >= 4);
    expect(calls, greaterThanOrEqualTo(4), reason: 'polling resumes while visible');
    await sub.cancel();
    await resumed.close();
  });
}
