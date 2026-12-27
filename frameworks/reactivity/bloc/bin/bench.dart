import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:reactivity_bench_core/reactivity_bench_core.dart';

class _IntCubit extends Cubit<int> {
  _IntCubit(super.initial);
  void set(int value) => emit(value);
}

Future<void> _drainMicrotasks() => Future<void>.delayed(Duration.zero);

class BlocSuite extends ReactivitySuite {
  @override
  String get name => 'bloc';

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
    final s = _IntCubit(0);
    var last = 1;
    Completer<int>? pending;
    final sub = s.stream.listen((v) {
      last = v * 2 + 1;
      pending?.complete(last);
      pending = null;
    });

    Future<int> setAndWait(int v) {
      final c = Completer<int>();
      pending = c;
      s.set(v);
      return c.future;
    }

    return ReactivityCase(
      name: 'single_update',
      verify: () async {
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
    final s = _IntCubit(0);
    var checksum = 0;
    var calls = 0;
    var remaining = 0;
    Completer<int>? pending;

    final subs = List.generate(
      100,
      (_) => s.stream.listen((v) {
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
      s.set(v);
      return c.future;
    }

    return ReactivityCase(
      name: 'fan_out_100',
      verify: () async {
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
    final s = _IntCubit(0);
    final nodes = List.generate(50, (_) => _IntCubit(0));
    final subs = <StreamSubscription<int>>[];
    subs.add(s.stream.listen((v) => nodes[0].set(v + 1)));
    for (var i = 1; i < 50; i++) {
      final curr = nodes[i];
      subs.add(nodes[i - 1].stream.listen((v) => curr.set(v + 1)));
    }
    var last = 0;
    Completer<int>? pending;
    subs.add(nodes.last.stream.listen((v) {
      last = v;
      pending?.complete(v);
      pending = null;
    }));

    Future<int> setAndWait(int v) {
      final c = Completer<int>();
      pending = c;
      s.set(v);
      return c.future;
    }

    return ReactivityCase(
      name: 'deep_chain_50',
      verify: () async {
        await setAndWait(10);
        expectEq(last, 60, 'deep_chain_50');
        return const PreflightResult();
      },
      runStep: (step) => setAndWait(step),
      dispose: () {
        for (final sub in subs) {
          sub.cancel();
        }
        for (final n in nodes) {
          n.close();
        }
        s.close();
      },
    );
  }

  ReactivityCase _diamond100() {
    final s = _IntCubit(0);
    final branches = List.generate(100, (i) => _IntCubit(i));
    final agg = _IntCubit(4950);
    final subs = <StreamSubscription<int>>[];

    for (var i = 0; i < 100; i++) {
      final idx = i;
      subs.add(s.stream.listen((v) => branches[idx].set(v + idx)));
      subs.add(branches[idx].stream.listen((_) {
        var sum = 0;
        for (var j = 0; j < 100; j++) {
          sum += branches[j].state;
        }
        agg.set(sum);
      }));
    }

    var last = 0;
    var calls = 0;
    subs.add(agg.stream.listen((v) {
      last = v;
      calls++;
    }));

    Future<int> setAndWait(int v) async {
      final expected = 100 * v + 4950;
      s.set(v);
      while (last != expected) {
        await _drainMicrotasks();
      }
      return last;
    }

    return ReactivityCase(
      name: 'diamond_100',
      verify: () async {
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
              : 'Fired $calls notifications per diamond update (stream-based Cubits are not glitch-free)',
        );
      },
      runStep: (step) => setAndWait(step),
      dispose: () {
        for (final sub in subs) {
          sub.cancel();
        }
        agg.close();
        for (final b in branches) {
          b.close();
        }
        s.close();
      },
    );
  }

  ReactivityCase _wideSparse1000() {
    final sources = List.generate(1000, (_) => _IntCubit(0));
    final lastBySelector = List<int>.filled(100, 0);
    var calls = 0;
    Completer<int>? pending;
    final subs = <StreamSubscription<int>>[];

    for (var j = 0; j < 100; j++) {
      final idx = j;
      final base = j * 10;
      void recompute(int _) {
        final v =
            sources[base].state + sources[base + 1].state + sources[base + 2].state;
        lastBySelector[idx] = v;
        calls++;
        pending?.complete(v);
        pending = null;
      }

      subs.add(sources[base].stream.listen(recompute));
      subs.add(sources[base + 1].stream.listen(recompute));
      subs.add(sources[base + 2].stream.listen(recompute));
    }

    Future<int> mutate(int idx, int val) {
      final c = Completer<int>();
      pending = c;
      sources[idx * 10].set(val);
      return c.future;
    }

    return ReactivityCase(
      name: 'wide_sparse_1000',
      verify: () async {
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
    final sources = List.generate(10, (_) => _IntCubit(0));
    final agg = _IntCubit(0);
    final subs = <StreamSubscription<int>>[];
    for (var i = 0; i < 10; i++) {
      subs.add(sources[i].stream.listen((_) {
        var sum = 0;
        for (var j = 0; j < 10; j++) {
          sum += sources[j].state;
        }
        agg.set(sum);
      }));
    }
    var last = 0;
    var calls = 0;
    subs.add(agg.stream.listen((v) {
      last = v;
      calls++;
    }));

    Future<int> batchSet(int base) async {
      final expected = 10 * base + 45;
      for (var i = 0; i < 10; i++) {
        sources[i].set(base + i);
      }
      while (last != expected) {
        await _drainMicrotasks();
      }
      return last;
    }

    return ReactivityCase(
      name: 'batch_update',
      verify: () async {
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
        for (final sub in subs) {
          sub.cancel();
        }
        agg.close();
        for (final s in sources) {
          s.close();
        }
      },
    );
  }

  ReactivityCase _createDispose1000() {
    Future<int> runOnce(int step) async {
      final cubits = List.generate(1000, (i) => _IntCubit(step + i));
      final subs = <StreamSubscription<int>>[];
      var sum = 0;
      for (var i = 0; i < 1000; i++) {
        sum += cubits[i].state + 1;
        subs.add(cubits[i].stream.listen((_) {}));
      }
      for (var i = 0; i < 1000; i++) {
        await subs[i].cancel();
        await cubits[i].close();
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
  await BlocSuite().run(args);
}
