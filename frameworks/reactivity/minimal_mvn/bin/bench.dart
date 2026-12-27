import 'package:minimal_mvn/minimal_mvn.dart';
import 'package:reactivity_bench_core/reactivity_bench_core.dart';

class _IntNotifier extends MMNotifier<int> {
  _IntNotifier([super.initial = 0]);
  void set(int value) => notify(value);
}

class MinimalMvnSuite extends ReactivitySuite {
  @override
  String get name => 'minimal_mvn';

  @override
  String get paradigm => 'notifier';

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
    final manager = MMManager(() => _IntNotifier(0));
    final notifier = manager.notifier;
    final derived = notifier.select((s) => s * 2 + 1);
    var last = derived.value;
    void listener() => last = derived.value;
    derived.addListener(listener);

    return ReactivityCase(
      name: 'single_update',
      verify: () {
        for (var i = 1; i <= 10; i++) {
          notifier.set(i);
        }
        expectEq(last, 21, 'single_update');
        return const PreflightResult();
      },
      runStep: (step) {
        notifier.set(step);
        return last;
      },
      dispose: () {
        derived.removeListener(listener);
        notifier.dispose();
      },
    );
  }

  ReactivityCase _fanOut100() {
    final manager = MMManager(() => _IntNotifier(0));
    final notifier = manager.notifier;
    var checksum = 0;
    var calls = 0;
    final listeners = List.generate(
      100,
      (_) => () {
        checksum += notifier.state;
        calls++;
      },
    );
    for (final l in listeners) {
      notifier.addListener(l);
    }

    return ReactivityCase(
      name: 'fan_out_100',
      verify: () {
        checksum = 0;
        calls = 0;
        notifier.set(7);
        expectEq(checksum, 700, 'fan_out_100 checksum');
        expectEq(calls, 100, 'fan_out_100 calls');
        return const PreflightResult();
      },
      runStep: (step) {
        checksum = 0;
        notifier.set(step);
        return checksum;
      },
      dispose: () {
        for (final l in listeners) {
          notifier.removeListener(l);
        }
        notifier.dispose();
      },
    );
  }

  ReactivityCase _deepChain50() {
    final root = _IntNotifier(0);
    final nodes = List.generate(50, (_) => _IntNotifier(0));
    final removers = <void Function()>[];

    void link(_IntNotifier from, _IntNotifier to) {
      void cb() => to.set(from.state + 1);
      from.addListener(cb);
      removers.add(() => from.removeListener(cb));
    }

    link(root, nodes[0]);
    for (var i = 1; i < 50; i++) {
      link(nodes[i - 1], nodes[i]);
    }

    var last = 0;
    void endListener() => last = nodes.last.state;
    nodes.last.addListener(endListener);

    return ReactivityCase(
      name: 'deep_chain_50',
      verify: () {
        root.set(10);
        expectEq(last, 60, 'deep_chain_50');
        return const PreflightResult();
      },
      runStep: (step) {
        root.set(step);
        return last;
      },
      dispose: () {
        nodes.last.removeListener(endListener);
        for (final r in removers) {
          r();
        }
        for (final n in nodes) {
          n.dispose();
        }
        root.dispose();
      },
    );
  }

  ReactivityCase _diamond100() {
    final root = _IntNotifier(0);
    final branches = List.generate(100, (i) => root.select((v) => v + i));
    final agg = _IntNotifier(4950);
    final removers = <void Function()>[];

    void recompute() {
      var sum = 0;
      for (var i = 0; i < 100; i++) {
        sum += branches[i].value;
      }
      agg.set(sum);
    }

    for (var i = 0; i < 100; i++) {
      final b = branches[i];
      b.addListener(recompute);
      removers.add(() => b.removeListener(recompute));
    }

    var last = agg.state;
    var calls = 0;
    void endListener() {
      last = agg.state;
      calls++;
    }

    agg.addListener(endListener);

    return ReactivityCase(
      name: 'diamond_100',
      verify: () {
        calls = 0;
        root.set(1);
        expectEq(last, 5050, 'diamond_100 step 1');
        calls = 0;
        root.set(2);
        expectEq(last, 5150, 'diamond_100 step 2');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications per diamond update (ChangeNotifier push is not glitch-free)',
        );
      },
      runStep: (step) {
        root.set(step);
        return last;
      },
      dispose: () {
        agg.removeListener(endListener);
        for (final r in removers) {
          r();
        }
        agg.dispose();
        root.dispose();
      },
    );
  }

  ReactivityCase _wideSparse1000() {
    final sources = List.generate(1000, (_) => _IntNotifier(0));
    final lastBySelector = List<int>.filled(100, 0);
    var calls = 0;
    final removers = <void Function()>[];

    for (var j = 0; j < 100; j++) {
      final idx = j;
      final base = j * 10;
      void recompute() {
        lastBySelector[idx] =
            sources[base].state + sources[base + 1].state + sources[base + 2].state;
        calls++;
      }

      sources[base].addListener(recompute);
      sources[base + 1].addListener(recompute);
      sources[base + 2].addListener(recompute);
      removers.add(() {
        sources[base].removeListener(recompute);
        sources[base + 1].removeListener(recompute);
        sources[base + 2].removeListener(recompute);
      });
    }

    return ReactivityCase(
      name: 'wide_sparse_1000',
      verify: () {
        calls = 0;
        sources[50].set(42);
        expectEq(lastBySelector[5], 42, 'wide_sparse_1000');
        final fired = calls;
        sources[50].set(0);
        return PreflightResult(
          glitchFree: fired == 1,
          warningMessage: fired == 1
              ? null
              : 'Fired $fired selector notifications for 1 source mutation',
        );
      },
      runStep: (step) {
        final j = step % 100;
        sources[j * 10].set(step);
        return lastBySelector[j];
      },
      dispose: () {
        for (final r in removers) {
          r();
        }
        for (final s in sources) {
          s.dispose();
        }
      },
    );
  }

  ReactivityCase _batchUpdate() {
    final sources = List.generate(10, (_) => _IntNotifier(0));
    final agg = _IntNotifier(0);
    final removers = <void Function()>[];

    void recompute() {
      var total = 0;
      for (var i = 0; i < 10; i++) {
        total += sources[i].state;
      }
      agg.set(total);
    }

    for (var i = 0; i < 10; i++) {
      final s = sources[i];
      s.addListener(recompute);
      removers.add(() => s.removeListener(recompute));
    }

    var last = agg.state;
    var calls = 0;
    void endListener() {
      last = agg.state;
      calls++;
    }

    agg.addListener(endListener);

    return ReactivityCase(
      name: 'batch_update',
      verify: () {
        calls = 0;
        for (var i = 0; i < 10; i++) {
          sources[i].set(10 + i);
        }
        expectEq(last, 145, 'batch_update');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications during 10-source update (no batch primitive)',
        );
      },
      runStep: (step) {
        for (var i = 0; i < 10; i++) {
          sources[i].set(step + i);
        }
        return last;
      },
      dispose: () {
        agg.removeListener(endListener);
        for (final r in removers) {
          r();
        }
        agg.dispose();
        for (final s in sources) {
          s.dispose();
        }
      },
    );
  }

  ReactivityCase _createDispose1000() {
    int runOnce(int step) {
      final managers = List.generate(
        1000,
        (i) => MMManager(() => _IntNotifier(step + i), autodispose: true),
      );
      final removers = <void Function()>[];
      var sum = 0;
      for (var i = 0; i < 1000; i++) {
        final notifier = managers[i].notifier;
        final sel = notifier.select((v) => v + 1);
        sum += sel.value;
        void cb() {}
        sel.addListener(cb);
        removers.add(() => sel.removeListener(cb));
      }
      for (var i = 0; i < 1000; i++) {
        removers[i]();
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

Future<void> main(List<String> args) async {
  await MinimalMvnSuite().run(args);
}
