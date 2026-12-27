import 'dart:async';

import 'package:reactivity_bench_core/reactivity_bench_core.dart';
import 'package:rxdart/rxdart.dart';

Future<void> _drainMicrotasks() => Future<void>.delayed(Duration.zero);

class RxDartSuite extends ReactivitySuite {
  @override
  String get name => 'rxdart';

  @override
  String get paradigm => 'stream';

  @override
  List<ReactivityCase> buildCases() => [
        _singleUpdate(),
        _fanOut100(),
        _deepChain50(),
        _diamond100(),
        _wideSparse1000(),
        _batchUpdate(),
        _createDispose1000(),
      ];

  ReactivityCase _singleUpdate() {
    final s = BehaviorSubject<int>.seeded(0);
    var last = 0;
    Completer<int>? pending;
    final sub = s.map((v) => v * 2 + 1).listen((v) {
      last = v;
      pending?.complete(v);
      pending = null;
    });

    Future<int> setAndWait(int v) {
      final c = Completer<int>();
      pending = c;
      s.add(v);
      return c.future;
    }

    return ReactivityCase(
      name: 'single_update',
      verify: () async {
        await _drainMicrotasks();
        for (var i = 1; i <= 10; i++) {
          await setAndWait(i);
        }
        expectEq(last, 21, 'single_update');
        return const PreflightResult();
      },
      runStep: (step) => setAndWait(step),
      dispose: () {
        sub.cancel();
        s.close();
      },
    );
  }

  ReactivityCase _fanOut100() {
    final s = BehaviorSubject<int>.seeded(0);
    var checksum = 0;
    var calls = 0;
    var remaining = 0;
    Completer<int>? pending;

    final subs = List.generate(
      100,
      (_) => s.listen((v) {
        checksum += v;
        calls++;
        remaining--;
        if (remaining == 0 && pending != null) {
          pending!.complete(checksum);
          pending = null;
        }
      }),
    );

    Future<int> setAndWait(int v) {
      checksum = 0;
      remaining = 100;
      final c = Completer<int>();
      pending = c;
      s.add(v);
      return c.future;
    }

    return ReactivityCase(
      name: 'fan_out_100',
      verify: () async {
        await _drainMicrotasks();
        calls = 0;
        await setAndWait(7);
        expectEq(checksum, 700, 'fan_out_100 checksum');
        expectEq(calls, 100, 'fan_out_100 calls');
        return const PreflightResult();
      },
      runStep: (step) => setAndWait(step),
      dispose: () {
        for (final sub in subs) {
          sub.cancel();
        }
        s.close();
      },
    );
  }

  ReactivityCase _deepChain50() {
    final s = BehaviorSubject<int>.seeded(0);
    Stream<int> stream = s.stream;
    for (var i = 0; i < 50; i++) {
      stream = stream.map((v) => v + 1);
    }
    var last = 0;
    Completer<int>? pending;
    final sub = stream.listen((v) {
      last = v;
      pending?.complete(v);
      pending = null;
    });

    Future<int> setAndWait(int v) {
      final c = Completer<int>();
      pending = c;
      s.add(v);
      return c.future;
    }

    return ReactivityCase(
      name: 'deep_chain_50',
      verify: () async {
        await _drainMicrotasks();
        await setAndWait(10);
        expectEq(last, 60, 'deep_chain_50');
        return const PreflightResult();
      },
      runStep: (step) => setAndWait(step),
      dispose: () {
        sub.cancel();
        s.close();
      },
    );
  }

  ReactivityCase _diamond100() {
    final s = BehaviorSubject<int>.seeded(0);
    final branches = List.generate(100, (i) => s.map((v) => v + i));
    final agg = Rx.combineLatestList<int>(branches).map((vals) {
      var sum = 0;
      for (var i = 0; i < vals.length; i++) {
        sum += vals[i];
      }
      return sum;
    });
    var last = 0;
    var calls = 0;
    final sub = agg.listen((v) {
      last = v;
      calls++;
    });

    Future<int> setAndWait(int v) async {
      final expected = 100 * v + 4950;
      s.add(v);
      while (last != expected) {
        await _drainMicrotasks();
      }
      return last;
    }

    return ReactivityCase(
      name: 'diamond_100',
      verify: () async {
        await _drainMicrotasks();
        calls = 0;
        await setAndWait(1);
        expectEq(last, 5050, 'diamond_100 step 1');
        calls = 0;
        await setAndWait(2);
        expectEq(last, 5150, 'diamond_100 step 2');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications per diamond update (combineLatest is not glitch-free)',
        );
      },
      runStep: (step) => setAndWait(step),
      dispose: () {
        sub.cancel();
        s.close();
      },
    );
  }

  ReactivityCase _wideSparse1000() {
    final sources = List.generate(1000, (_) => BehaviorSubject<int>.seeded(0));
    final lastBySelector = List<int>.filled(100, 0);
    var calls = 0;
    Completer<int>? pending;
    final subs = List.generate(
      100,
      (j) => Rx.combineLatest3<int, int, int, int>(
        sources[j * 10],
        sources[j * 10 + 1],
        sources[j * 10 + 2],
        (a, b, c) => a + b + c,
      ).listen((v) {
        lastBySelector[j] = v;
        calls++;
        pending?.complete(v);
        pending = null;
      }),
    );

    Future<int> mutate(int idx, int val) {
      final c = Completer<int>();
      pending = c;
      sources[idx * 10].add(val);
      return c.future;
    }

    return ReactivityCase(
      name: 'wide_sparse_1000',
      verify: () async {
        await _drainMicrotasks();
        calls = 0;
        await mutate(5, 42);
        expectEq(lastBySelector[5], 42, 'wide_sparse_1000');
        final fired = calls;
        await mutate(5, 0);
        return PreflightResult(
          glitchFree: fired == 1,
          warningMessage: fired == 1
              ? null
              : 'Fired $fired selector notifications for 1 source mutation',
        );
      },
      runStep: (step) => mutate(step % 100, step),
      dispose: () {
        for (final sub in subs) {
          sub.cancel();
        }
        for (final s in sources) {
          s.close();
        }
      },
    );
  }

  ReactivityCase _batchUpdate() {
    final sources = List.generate(10, (_) => BehaviorSubject<int>.seeded(0));
    final sum = Rx.combineLatestList<int>(sources).map((vals) {
      var total = 0;
      for (var i = 0; i < vals.length; i++) {
        total += vals[i];
      }
      return total;
    });
    var last = 0;
    var calls = 0;
    final sub = sum.listen((v) {
      last = v;
      calls++;
    });

    Future<int> batchSet(int base) async {
      final expected = 10 * base + 45;
      for (var i = 0; i < 10; i++) {
        sources[i].add(base + i);
      }
      while (last != expected) {
        await _drainMicrotasks();
      }
      return last;
    }

    return ReactivityCase(
      name: 'batch_update',
      verify: () async {
        await _drainMicrotasks();
        calls = 0;
        await batchSet(10);
        expectEq(last, 145, 'batch_update');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications during 10-source update (no batch primitive)',
        );
      },
      runStep: (step) => batchSet(step),
      dispose: () {
        sub.cancel();
        for (final s in sources) {
          s.close();
        }
      },
    );
  }

  ReactivityCase _createDispose1000() {
    Future<int> runOnce(int step) async {
      final subjects = List.generate(
        1000,
        (i) => BehaviorSubject<int>.seeded(step + i),
      );
      final subs = <StreamSubscription<int>>[];
      var sum = 0;
      var remaining = 1000;
      final done = Completer<void>();
      for (var i = 0; i < 1000; i++) {
        subs.add(subjects[i].map((v) => v + 1).listen((v) {
          sum += v;
          remaining--;
          if (remaining == 0 && !done.isCompleted) done.complete();
        }));
      }
      await done.future;
      for (var i = 0; i < 1000; i++) {
        await subs[i].cancel();
        await subjects[i].close();
      }
      return sum;
    }

    return ReactivityCase(
      name: 'create_dispose_1000',
      verify: () async {
        expectEq(await runOnce(1), 501500, 'create_dispose_1000');
        return const PreflightResult();
      },
      runStep: runOnce,
    );
  }
}

Future<void> main(List<String> args) async {
  await RxDartSuite().run(args);
}
