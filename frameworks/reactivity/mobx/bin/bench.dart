import 'package:mobx/mobx.dart';
import 'package:reactivity_bench_core/reactivity_bench_core.dart';

class MobxSuite extends ReactivitySuite {
  @override
  String get name => 'mobx';

  @override
  String get paradigm => 'signals';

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
    final s = Observable(0);
    final d = Computed(() => s.value * 2 + 1);
    var last = 0;
    final dispose = autorun((_) => last = d.value);

    return ReactivityCase(
      name: 'single_update',
      verify: () {
        for (var i = 1; i <= 10; i++) {
          runInAction(() => s.value = i);
        }
        expectEq(last, 21, 'single_update');
        return const PreflightResult();
      },
      runStep: (step) {
        runInAction(() => s.value = step);
        return last;
      },
      dispose: dispose,
    );
  }

  ReactivityCase _fanOut100() {
    final s = Observable(0);
    var checksum = 0;
    var calls = 0;
    final disposers = List.generate(
      100,
      (_) => autorun((_) {
        checksum += s.value;
        calls++;
      }),
    );

    return ReactivityCase(
      name: 'fan_out_100',
      verify: () {
        checksum = 0;
        calls = 0;
        runInAction(() => s.value = 7);
        expectEq(checksum, 700, 'fan_out_100 checksum');
        expectEq(calls, 100, 'fan_out_100 calls');
        return const PreflightResult();
      },
      runStep: (step) {
        checksum = 0;
        runInAction(() => s.value = step);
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
    final s = Observable(0);
    final nodes = <Computed<int>>[];
    nodes.add(Computed(() => s.value + 1));
    for (var i = 1; i < 50; i++) {
      final prev = nodes[i - 1];
      nodes.add(Computed(() => prev.value + 1));
    }
    var last = 0;
    final dispose = autorun((_) => last = nodes.last.value);

    return ReactivityCase(
      name: 'deep_chain_50',
      verify: () {
        runInAction(() => s.value = 10);
        expectEq(last, 60, 'deep_chain_50');
        return const PreflightResult();
      },
      runStep: (step) {
        runInAction(() => s.value = step);
        return last;
      },
      dispose: dispose,
    );
  }

  ReactivityCase _diamond100() {
    final s = Observable(0);
    final branches = List.generate(100, (i) => Computed(() => s.value + i));
    final agg = Computed(() {
      var sum = 0;
      for (var i = 0; i < 100; i++) {
        sum += branches[i].value;
      }
      return sum;
    });
    var last = 0;
    var calls = 0;
    final dispose = autorun((_) {
      last = agg.value;
      calls++;
    });

    return ReactivityCase(
      name: 'diamond_100',
      verify: () {
        calls = 0;
        runInAction(() => s.value = 1);
        expectEq(last, 5050, 'diamond_100 step 1');
        calls = 0;
        runInAction(() => s.value = 2);
        expectEq(last, 5150, 'diamond_100 step 2');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications per diamond update',
        );
      },
      runStep: (step) {
        runInAction(() => s.value = step);
        return last;
      },
      dispose: dispose,
    );
  }

  ReactivityCase _wideSparse1000() {
    final sources = List.generate(1000, (_) => Observable(0));
    final selectors = List.generate(
      100,
      (j) => Computed(
        () =>
            sources[j * 10].value +
            sources[j * 10 + 1].value +
            sources[j * 10 + 2].value,
      ),
    );
    final lastBySelector = List<int>.filled(100, 0);
    var calls = 0;
    final disposers = List.generate(
      100,
      (j) => autorun((_) {
        lastBySelector[j] = selectors[j].value;
        calls++;
      }),
    );

    return ReactivityCase(
      name: 'wide_sparse_1000',
      verify: () {
        calls = 0;
        runInAction(() => sources[50].value = 42);
        expectEq(lastBySelector[5], 42, 'wide_sparse_1000');
        final fired = calls;
        runInAction(() => sources[50].value = 0);
        return PreflightResult(
          glitchFree: fired == 1,
          warningMessage: fired == 1
              ? null
              : 'Fired $fired selector notifications for 1 source mutation',
        );
      },
      runStep: (step) {
        final j = step % 100;
        runInAction(() => sources[j * 10].value = step);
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
    final sources = List.generate(10, (_) => Observable(0));
    final sum = Computed(() {
      var total = 0;
      for (var i = 0; i < 10; i++) {
        total += sources[i].value;
      }
      return total;
    });
    var last = 0;
    var calls = 0;
    final dispose = autorun((_) {
      last = sum.value;
      calls++;
    });

    return ReactivityCase(
      name: 'batch_update',
      verify: () {
        calls = 0;
        runInAction(() {
          for (var i = 0; i < 10; i++) {
            sources[i].value = 10 + i;
          }
        });
        expectEq(last, 145, 'batch_update');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications during 10-source batch',
        );
      },
      runStep: (step) {
        runInAction(() {
          for (var i = 0; i < 10; i++) {
            sources[i].value = step + i;
          }
        });
        return last;
      },
      dispose: dispose,
    );
  }

  ReactivityCase _createDispose1000() {
    int runOnce(int step) {
      final disposers = <ReactionDisposer>[];
      var sum = 0;
      for (var i = 0; i < 1000; i++) {
        final s = Observable(step + i);
        final c = Computed(() => s.value + 1);
        disposers.add(autorun((_) => sum += c.value));
      }
      for (var i = 0; i < 1000; i++) {
        disposers[i]();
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
  await MobxSuite().run(args);
}
