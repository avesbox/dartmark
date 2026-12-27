import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

Object? _sink;

/// Canonical scenario metadata shared across all reactivity benchmarks.
const List<Map<String, String>> kReactivityScenarios = [
  {
    'id': 'single_update',
    'name': 'Single Update',
    'description':
        '1 source → 1 derived (x * 2 + 1) → 1 subscriber. Measures per-update dispatch floor.',
  },
  {
    'id': 'fan_out_100',
    'name': 'Fan-Out (100)',
    'description':
        '1 source observed by 100 independent subscribers. Measures listener iteration and notification cost.',
  },
  {
    'id': 'deep_chain_50',
    'name': 'Deep Chain (50)',
    'description':
        '50-level linear derived chain (s → c1 → … → c50 → subscriber). Measures propagation depth overhead.',
  },
  {
    'id': 'diamond_100',
    'name': 'Diamond (100)',
    'description':
        '1 source → 100 derived branches → 1 aggregator → 1 subscriber. Tests glitch-free convergence.',
  },
  {
    'id': 'wide_sparse_1000',
    'name': 'Wide Sparse (1,000)',
    'description':
        '1,000 sources with 100 selectors reading 3 sources each; mutates 1 source per step.',
  },
  {
    'id': 'batch_update',
    'name': 'Batch Update (10)',
    'description':
        'Mutates 10 sources in one batch feeding 1 combined derived subscriber. Tests update coalescing.',
  },
  {
    'id': 'create_dispose_1000',
    'name': 'Create & Dispose (1k)',
    'description':
        'Allocates 1,000 sources, 1,000 derived nodes, and 1,000 subscriptions, reads once, and disposes all.',
  },
];

/// Preflight verification outcome for a single reactivity benchmark case.
class PreflightResult {
  final bool glitchFree;
  final String? warningMessage;

  const PreflightResult({this.glitchFree = true, this.warningMessage});
}

/// One executable benchmark scenario inside a [ReactivitySuite].
class ReactivityCase {
  final String name;
  final FutureOr<PreflightResult> Function() verify;
  final FutureOr<Object?> Function(int step) runStep;
  final void Function()? dispose;

  const ReactivityCase({
    required this.name,
    required this.verify,
    required this.runStep,
    this.dispose,
  });
}

/// Throws [StateError] if [actual] != [expected] during preflight verification.
void expectEq(Object? actual, Object? expected, String label) {
  if (actual != expected) {
    throw StateError('Preflight failed [$label]: expected $expected, got $actual');
  }
}

/// Shared pure-Dart AOT runner for every reactivity / state management package.
abstract class ReactivitySuite {
  String get name;
  String get paradigm;

  List<ReactivityCase> buildCases();

  Future<void> run(List<String> args) async {
    final quick = args.contains('--quick');
    final rounds = quick ? 2 : 5;
    final warmupMs = quick ? 50 : 150;
    final roundMs = quick ? 60 : 150;
    const seed = 42;

    final cases = buildCases();
    final preflightByCase = <String, PreflightResult>{};
    final batchSizes = <String, int>{};

    try {
      // 1. Preflight verification gate before any timing starts.
      for (final c in cases) {
        preflightByCase[c.name] = await c.verify();
      }

      // 2. Calibrate batch sizes and warm up each case.
      var stepCounter = 1000;
      for (final c in cases) {
        final (batchSize, nextStep) =
            await _calibrateAndWarmup(c.runStep, warmupMs, stepCounter);
        batchSizes[c.name] = batchSize;
        stepCounter = nextStep;
      }

      // 3. Seeded-randomized rounds.
      final roundOpsPerSec = {for (final c in cases) c.name: <double>[]};
      final batchNsSamples = {for (final c in cases) c.name: <double>[]};
      final random = Random(seed);

      for (var r = 0; r < rounds; r++) {
        final order = List<ReactivityCase>.of(cases)..shuffle(random);
        for (final c in order) {
          final sample = await _measureRound(
            c.runStep,
            batchSizes[c.name]!,
            roundMs,
            stepCounter,
          );
          stepCounter = sample.nextStep;
          roundOpsPerSec[c.name]!.add(sample.opsPerSec);
          batchNsSamples[c.name]!.addAll(sample.batchNs);
        }
      }

      // 4. Emit one JSON line per scenario.
      for (final c in cases) {
        final ops = roundOpsPerSec[c.name]!;
        final meanOps = ops.reduce((a, b) => a + b) / ops.length;
        final variance =
            ops.map((x) => pow(x - meanOps, 2)).reduce((a, b) => a + b) /
                ops.length;
        final stdDev = sqrt(variance);
        final stdDevPct = meanOps == 0 ? 0.0 : (stdDev / meanOps) * 100;

        final ns = batchNsSamples[c.name]!..sort();
        final avgNs = ns.reduce((a, b) => a + b) / ns.length;
        final preflight = preflightByCase[c.name]!;

        stdout.writeln(jsonEncode({
          'package': name,
          'paradigm': paradigm,
          'name': c.name,
          'glitchFree': preflight.glitchFree,
          'warningMessage': preflight.warningMessage,
          'avgScore': meanOps,
          'stdDevPercentage': stdDevPct,
          'stdDev': stdDev,
          'avgTime': avgNs,
          'minTime': ns.first,
          'maxTime': ns.last,
          'p50Time': _percentile(ns, 0.50),
          'p75Time': _percentile(ns, 0.75),
          'p95Time': _percentile(ns, 0.95),
          'p99Time': _percentile(ns, 0.99),
        }));
      }
    } finally {
      for (final c in cases) {
        c.dispose?.call();
      }
    }

    if (_sink == Object()) {
      stderr.writeln('unreachable');
    }
  }
}

Future<(int batchSize, int nextStep)> _calibrateAndWarmup(
  FutureOr<Object?> Function(int step) runStep,
  int warmupMs,
  int startStep,
) async {
  var step = startStep;
  final warmupWatch = Stopwatch()..start();
  var batchSize = 1;
  while (true) {
    final probe = Stopwatch()..start();
    for (var i = 0; i < batchSize; i++) {
      final res = runStep(step++);
      _sink = res is Future ? await res : res;
    }
    probe.stop();
    if (probe.elapsedMicroseconds >= 1000 || batchSize >= 4096) {
      break;
    }
    batchSize *= 2;
  }
  while (warmupWatch.elapsedMilliseconds < warmupMs) {
    for (var i = 0; i < batchSize; i++) {
      final res = runStep(step++);
      _sink = res is Future ? await res : res;
    }
  }
  warmupWatch.stop();
  return (batchSize, step);
}

Future<({double opsPerSec, List<double> batchNs, int nextStep})> _measureRound(
  FutureOr<Object?> Function(int step) runStep,
  int batchSize,
  int roundMs,
  int startStep,
) async {
  var step = startStep;
  final batchNs = <double>[];
  final totalWatch = Stopwatch()..start();
  final batchWatch = Stopwatch();
  var totalOps = 0;
  var totalTicks = 0;

  while (totalWatch.elapsedMilliseconds < roundMs || totalOps == 0) {
    batchWatch
      ..reset()
      ..start();
    for (var i = 0; i < batchSize; i++) {
      final res = runStep(step++);
      _sink = res is Future ? await res : res;
    }
    batchWatch.stop();
    final ticks = batchWatch.elapsedTicks;
    totalTicks += ticks;
    totalOps += batchSize;
    batchNs.add(ticks * 1e9 / batchWatch.frequency / batchSize);
  }
  totalWatch.stop();

  final elapsedSeconds = totalTicks / batchWatch.frequency;
  final opsPerSec = elapsedSeconds > 0 ? totalOps / elapsedSeconds : 0.0;
  return (opsPerSec: opsPerSec, batchNs: batchNs, nextStep: step);
}

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final index = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return sorted[index];
}
