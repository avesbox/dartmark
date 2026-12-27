import 'package:reactivity_bench_core/reactivity_bench_core.dart';

class _Cell {
  int _value;
  final List<void Function()> _listeners = [];

  _Cell(this._value);

  int get value => _value;

  set value(int v) {
    if (_value == v) return;
    _value = v;
    for (var i = 0; i < _listeners.length; i++) {
      _listeners[i]();
    }
  }

  void Function() listen(void Function() cb) {
    _listeners.add(cb);
    return () => _listeners.remove(cb);
  }

  void dispose() => _listeners.clear();
}

class DartNativeSuite extends ReactivitySuite {
  @override
  String get name => 'dart_native';

  @override
  String get paradigm => 'baseline';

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
    final s = _Cell(0);
    var derived = 1;
    var last = 1;
    final dispose = s.listen(() {
      derived = s.value * 2 + 1;
      last = derived;
    });

    return ReactivityCase(
      name: 'single_update',
      verify: () {
        for (var i = 1; i <= 10; i++) {
          s.value = i;
        }
        expectEq(last, 21, 'single_update');
        return const PreflightResult();
      },
      runStep: (step) {
        s.value = step;
        return last;
      },
      dispose: dispose,
    );
  }

  ReactivityCase _fanOut100() {
    final s = _Cell(0);
    var checksum = 0;
    var calls = 0;
    final disposers = List.generate(
      100,
      (_) => s.listen(() {
        checksum += s.value;
        calls++;
      }),
    );

    return ReactivityCase(
      name: 'fan_out_100',
      verify: () {
        checksum = 0;
        calls = 0;
        s.value = 7;
        expectEq(checksum, 700, 'fan_out_100 checksum');
        expectEq(calls, 100, 'fan_out_100 calls');
        return const PreflightResult();
      },
      runStep: (step) {
        checksum = 0;
        s.value = step;
        return checksum;
      },
      dispose: () {
        for (final d in disposers) {
          d();
        }
      },
    );
  }

  ReactivityCase _deepChain50() {
    final s = _Cell(0);
    final nodes = List.generate(50, (_) => _Cell(0));
    final disposers = <void Function()>[];
    disposers.add(s.listen(() => nodes[0].value = s.value + 1));
    for (var i = 1; i < 50; i++) {
      final prev = nodes[i - 1];
      final curr = nodes[i];
      disposers.add(prev.listen(() => curr.value = prev.value + 1));
    }
    var last = 0;
    disposers.add(nodes.last.listen(() => last = nodes.last.value));

    return ReactivityCase(
      name: 'deep_chain_50',
      verify: () {
        s.value = 10;
        expectEq(last, 60, 'deep_chain_50');
        return const PreflightResult();
      },
      runStep: (step) {
        s.value = step;
        return last;
      },
      dispose: () {
        for (final d in disposers) {
          d();
        }
      },
    );
  }

  ReactivityCase _diamond100() {
    final s = _Cell(0);
    final branches = List<int>.filled(100, 0);
    var last = 0;
    var calls = 0;
    final dispose = s.listen(() {
      var sum = 0;
      for (var i = 0; i < 100; i++) {
        final v = s.value + i;
        branches[i] = v;
        sum += v;
      }
      last = sum;
      calls++;
    });

    return ReactivityCase(
      name: 'diamond_100',
      verify: () {
        calls = 0;
        s.value = 1;
        expectEq(last, 5050, 'diamond_100 step 1');
        calls = 0;
        s.value = 2;
        expectEq(last, 5150, 'diamond_100 step 2');
        expectEq(calls, 1, 'diamond_100 glitch-free');
        return const PreflightResult();
      },
      runStep: (step) {
        s.value = step;
        return last;
      },
      dispose: dispose,
    );
  }

  ReactivityCase _wideSparse1000() {
    final sources = List.generate(1000, (_) => _Cell(0));
    final lastBySelector = List<int>.filled(100, 0);
    var calls = 0;
    final disposers = <void Function()>[];
    for (var j = 0; j < 100; j++) {
      final base = j * 10;
      void recompute() {
        lastBySelector[j] =
            sources[base].value + sources[base + 1].value + sources[base + 2].value;
        calls++;
      }

      disposers.add(sources[base].listen(recompute));
      disposers.add(sources[base + 1].listen(recompute));
      disposers.add(sources[base + 2].listen(recompute));
    }

    return ReactivityCase(
      name: 'wide_sparse_1000',
      verify: () {
        calls = 0;
        sources[50].value = 42;
        expectEq(lastBySelector[5], 42, 'wide_sparse_1000');
        expectEq(calls, 1, 'wide_sparse_1000 calls');
        sources[50].value = 0;
        return const PreflightResult();
      },
      runStep: (step) {
        final j = step % 100;
        sources[j * 10].value = step;
        return lastBySelector[j];
      },
      dispose: () {
        for (final d in disposers) {
          d();
        }
      },
    );
  }

  ReactivityCase _batchUpdate() {
    final values = List<int>.filled(10, 0);
    var last = 0;
    var calls = 0;
    final listeners = <void Function()>[];
    listeners.add(() {
      var sum = 0;
      for (var i = 0; i < 10; i++) {
        sum += values[i];
      }
      last = sum;
      calls++;
    });

    void updateBatch(int base) {
      for (var i = 0; i < 10; i++) {
        values[i] = base + i;
      }
      for (var i = 0; i < listeners.length; i++) {
        listeners[i]();
      }
    }

    return ReactivityCase(
      name: 'batch_update',
      verify: () {
        calls = 0;
        updateBatch(10);
        expectEq(last, 145, 'batch_update');
        expectEq(calls, 1, 'batch_update coalesced');
        return const PreflightResult();
      },
      runStep: (step) {
        updateBatch(step);
        return last;
      },
      dispose: listeners.clear,
    );
  }

  ReactivityCase _createDispose1000() {
    int runOnce(int step) {
      final cells = List.generate(1000, (i) => _Cell(step + i));
      final disposers = List<void Function()>.filled(1000, _noop);
      var sum = 0;
      for (var i = 0; i < 1000; i++) {
        final c = cells[i];
        var derived = c.value + 1;
        sum += derived;
        disposers[i] = c.listen(() {
          derived = c.value + 1;
        });
      }
      for (var i = 0; i < 1000; i++) {
        disposers[i]();
        cells[i].dispose();
      }
      return sum;
    }

    return ReactivityCase(
      name: 'create_dispose_1000',
      verify: () {
        expectEq(runOnce(1), 501500, 'create_dispose_1000');
        return const PreflightResult();
      },
      runStep: runOnce,
    );
  }
}

void _noop() {}

Future<void> main(List<String> args) async {
  await DartNativeSuite().run(args);
}
