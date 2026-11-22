import 'dart:async';

/// Authorized snapshots, with serialized reads and a trailing refresh when an
/// invalidation arrives during a read. Errors do not stop later recovery.
Stream<T> liveQuery<T>({
  required Future<T> Function() fetch,
  required Stream<void> changes,
  Duration interval = const Duration(seconds: 5),
  // The safety-net poll runs only while this returns true (e.g. the browser tab is visible).
  // Realtime invalidations still refresh at any time.
  bool Function()? shouldPoll,
  // Fires when the app becomes visible again; refreshes at once to catch up.
  Stream<void>? resumed,
}) {
  late StreamController<T> controller;
  StreamSubscription<void>? subscription, resumedSubscription;
  Timer? timer;
  var stopped = false, running = false, pending = false;

  Future<void> refresh() async {
    if (stopped) return;
    if (running) {
      pending = true;
      return;
    }
    running = true;
    do {
      pending = false;
      try {
        final value = await fetch();
        if (!stopped) controller.add(value);
      } catch (error, stack) {
        if (!stopped) controller.addError(error, stack);
      }
    } while (pending && !stopped);
    running = false;
  }

  controller = StreamController<T>(
    onListen: () {
      subscription = changes.listen(
        (_) => refresh(),
        onError: (Object _, StackTrace _) {
          refresh();
        },
      );
      resumedSubscription = resumed?.listen((_) => refresh());
      timer = Timer.periodic(interval, (_) {
        if (!running && (shouldPoll?.call() ?? true)) refresh();
      });
      refresh();
    },
    onCancel: () async {
      stopped = true;
      timer?.cancel();
      await resumedSubscription?.cancel();
      await subscription?.cancel();
    },
  );
  return controller.stream;
}

