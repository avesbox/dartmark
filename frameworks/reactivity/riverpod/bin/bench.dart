import 'package:reactivity_bench_core/reactivity_bench_core.dart';
import 'package:riverpod/riverpod.dart';

class _IntNotifier extends Notifier<int> {
  final int _initial;
  _IntNotifier([this._initial = 0]);

  @override
  int build() => _initial;

  void set(int value) => state = value;
}

class RiverpodSuite extends ReactivitySuite {
  @override
  String get name => 'riverpod';

  @override
  String get paradigm => 'container';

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
    final container = ProviderContainer();
    final src = NotifierProvider<_IntNotifier, int>(_IntNotifier.new);
    final derived = Provider<int>((ref) => ref.watch(src) * 2 + 1);
    var last = 0;
    final sub = container.listen<int>(
      derived,
      (_, next) => last = next,
      fireImmediately: true,
    );

    return ReactivityCase(
      name: 'single_update',
      verify: () async {
        final notifier = container.read(src.notifier);
        for (var i = 1; i <= 10; i++) {
          notifier.set(i);
          await container.pump();
        }
        expectEq(last, 21, 'single_update');
        return const PreflightResult();
      },
      runStep: (step) async {
        container.read(src.notifier).set(step);
        await container.pump();
        return last;
      },
      dispose: () {
        sub.close();
        container.dispose();
      },
    );
  }

  ReactivityCase _fanOut100() {
    final container = ProviderContainer();
    final src = NotifierProvider<_IntNotifier, int>(_IntNotifier.new);
    var checksum = 0;
    var calls = 0;
    final subs = List.generate(
      100,
      (_) => container.listen<int>(src, (_, next) {
        checksum += next;
        calls++;
      }),
    );

    return ReactivityCase(
      name: 'fan_out_100',
      verify: () {
        checksum = 0;
        calls = 0;
        container.read(src.notifier).set(7);
        expectEq(checksum, 700, 'fan_out_100 checksum');
        expectEq(calls, 100, 'fan_out_100 calls');
        return const PreflightResult();
      },
      runStep: (step) {
        checksum = 0;
        container.read(src.notifier).set(step);
        return checksum;
      },
      dispose: () {
        for (final s in subs) {
          s.close();
        }
        container.dispose();
      },
    );
  }

  ReactivityCase _deepChain50() {
    final container = ProviderContainer();
    final src = NotifierProvider<_IntNotifier, int>(_IntNotifier.new);
    final nodes = <Provider<int>>[];
    nodes.add(Provider<int>((ref) => ref.watch(src) + 1));
    for (var i = 1; i < 50; i++) {
      final prev = nodes[i - 1];
      nodes.add(Provider<int>((ref) => ref.watch(prev) + 1));
    }
    var last = 0;
    final sub = container.listen<int>(
      nodes.last,
      (_, next) => last = next,
      fireImmediately: true,
    );

    return ReactivityCase(
      name: 'deep_chain_50',
      verify: () async {
        container.read(src.notifier).set(10);
        await container.pump();
        expectEq(last, 60, 'deep_chain_50');
        return const PreflightResult();
      },
      runStep: (step) async {
        container.read(src.notifier).set(step);
        await container.pump();
        return last;
      },
      dispose: () {
        sub.close();
        container.dispose();
      },
    );
  }

  ReactivityCase _diamond100() {
    final container = ProviderContainer();
    final src = NotifierProvider<_IntNotifier, int>(_IntNotifier.new);
    final branches = List.generate(
      100,
      (i) => Provider<int>((ref) => ref.watch(src) + i),
    );
    final agg = Provider<int>((ref) {
      var sum = 0;
      for (var i = 0; i < 100; i++) {
        sum += ref.watch(branches[i]);
      }
      return sum;
    });
    var last = 0;
    var calls = 0;
    final sub = container.listen<int>(
      agg,
      (_, next) {
        last = next;
        calls++;
      },
      fireImmediately: true,
    );

    return ReactivityCase(
      name: 'diamond_100',
      verify: () async {
        calls = 0;
        container.read(src.notifier).set(1);
        await container.pump();
        expectEq(last, 5050, 'diamond_100 step 1');
        calls = 0;
        container.read(src.notifier).set(2);
        await container.pump();
        expectEq(last, 5150, 'diamond_100 step 2');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications per diamond update',
        );
      },
      runStep: (step) async {
        container.read(src.notifier).set(step);
        await container.pump();
        return last;
      },
      dispose: () {
        sub.close();
        container.dispose();
      },
    );
  }

  ReactivityCase _wideSparse1000() {
    final container = ProviderContainer();
    final sources = List.generate(
      1000,
      (_) => NotifierProvider<_IntNotifier, int>(_IntNotifier.new),
    );
    final selectors = List.generate(
      100,
      (j) => Provider<int>(
        (ref) =>
            ref.watch<int>(sources[j * 10]) +
            ref.watch<int>(sources[j * 10 + 1]) +
            ref.watch<int>(sources[j * 10 + 2]),
      ),
    );
    final lastBySelector = List<int>.filled(100, 0);
    var calls = 0;
    final subs = List.generate(
      100,
      (j) => container.listen<int>(
        selectors[j],
        (_, next) {
          lastBySelector[j] = next;
          calls++;
        },
        fireImmediately: true,
      ),
    );

    return ReactivityCase(
      name: 'wide_sparse_1000',
      verify: () async {
        calls = 0;
        container.read(sources[50].notifier).set(42);
        await container.pump();
        expectEq(lastBySelector[5], 42, 'wide_sparse_1000');
        final fired = calls;
        container.read(sources[50].notifier).set(0);
        await container.pump();
        return PreflightResult(
          glitchFree: fired == 1,
          warningMessage: fired == 1
              ? null
              : 'Fired $fired selector notifications for 1 source mutation',
        );
      },
      runStep: (step) async {
        final j = step % 100;
        container.read(sources[j * 10].notifier).set(step);
        await container.pump();
        return lastBySelector[j];
      },
      dispose: () {
        for (final s in subs) {
          s.close();
        }
        container.dispose();
      },
    );
  }

  ReactivityCase _batchUpdate() {
    final container = ProviderContainer();
    final sources = List.generate(
      10,
      (_) => NotifierProvider<_IntNotifier, int>(_IntNotifier.new),
    );
    final sum = Provider<int>((ref) {
      var total = 0;
      for (var i = 0; i < 10; i++) {
        total += ref.watch(sources[i]);
      }
      return total;
    });
    var last = 0;
    var calls = 0;
    final sub = container.listen<int>(
      sum,
      (_, next) {
        last = next;
        calls++;
      },
      fireImmediately: true,
    );

    return ReactivityCase(
      name: 'batch_update',
      verify: () async {
        calls = 0;
        for (var i = 0; i < 10; i++) {
          container.read(sources[i].notifier).set(10 + i);
        }
        await container.pump();
        expectEq(last, 145, 'batch_update');
        return PreflightResult(
          glitchFree: calls == 1,
          warningMessage: calls == 1
              ? null
              : 'Fired $calls notifications during 10-source update',
        );
      },
      runStep: (step) async {
        for (var i = 0; i < 10; i++) {
          container.read(sources[i].notifier).set(step + i);
        }
        await container.pump();
        return last;
      },
      dispose: () {
        sub.close();
        container.dispose();
      },
    );
  }

  ReactivityCase _createDispose1000() {
    int runOnce(int step) {
      final container = ProviderContainer();
      final subs = <ProviderSubscription<int>>[];
      var sum = 0;
      for (var i = 0; i < 1000; i++) {
        final init = step + i;
        final src = NotifierProvider<_IntNotifier, int>(() => _IntNotifier(init));
        final derived = Provider<int>((ref) => ref.watch(src) + 1);
        subs.add(
          container.listen<int>(
            derived,
            (_, next) => sum += next,
            fireImmediately: true,
          ),
        );
      }
      for (final s in subs) {
        s.close();
      }
      container.dispose();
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
  await RiverpodSuite().run(args);
}
