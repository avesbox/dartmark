import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/reactivity_config.dart';
import 'package:dartmark/src/reactivity_runner.dart';
import 'package:test/test.dart';

void main() {
  group('Reactivity config & runner', () {
    test('parses baseline and package metadata from configs/reactivity/*.yaml',
        () {
      final nativeCfg = ReactivityBenchmarkConfig.fromYaml(
        File('configs/reactivity/dart_native.yaml'),
      );
      final mvnCfg = ReactivityBenchmarkConfig.fromYaml(
        File('configs/reactivity/minimal_mvn.yaml'),
      );
      final signalsCfg = ReactivityBenchmarkConfig.fromYaml(
        File('configs/reactivity/signals_core.yaml'),
      );

      expect(nativeCfg.name, 'dart_native');
      expect(nativeCfg.isBaseline, isTrue);
      expect(nativeCfg.paradigm, 'baseline');

      expect(mvnCfg.name, 'minimal_mvn');
      expect(mvnCfg.isBaseline, isFalse);
      expect(mvnCfg.paradigm, 'notifier');

      expect(signalsCfg.name, 'signals_core');
      expect(signalsCfg.paradigm, 'signals');
    });

    test('parses JSON-lines output and attaches signed vsBaselinePct deltas',
        () {
      final raw = [
        jsonEncode({
          'package': 'signals_core',
          'paradigm': 'signals',
          'name': 'diamond_100',
          'glitchFree': true,
          'warningMessage': null,
          'avgScore': 125000.0,
          'stdDevPercentage': 1.2,
          'stdDev': 1500.0,
          'avgTime': 8000.0,
          'minTime': 7500.0,
          'maxTime': 9000.0,
          'p50Time': 7900.0,
          'p75Time': 8200.0,
          'p95Time': 8600.0,
          'p99Time': 8900.0,
        }),
      ].join('\n');

      final parsed = ReactivityRunner.parseBenchmarkLines(raw);
      expect(parsed, hasLength(1));
      expect(parsed.first['name'], 'diamond_100');
      expect(parsed.first['glitchFree'], isTrue);

      final results = <Map<String, dynamic>>[
        {
          'package': 'dart_native',
          'isBaseline': true,
          'benchmarks': [
            {'name': 'diamond_100', 'avgScore': 100000.0},
          ],
        },
        {
          'package': 'signals_core',
          'benchmarks': parsed,
        },
        {
          'package': 'minimal_mvn',
          'benchmarks': [
            {'name': 'diamond_100', 'avgScore': 75000.0},
          ],
        },
      ];

      ReactivityRunner.attachBaselineDeltas(
        results,
        baselinePackage: 'dart_native',
      );

      expect(results[0]['benchmarks'][0]['vsBaselinePct'], 0.0);
      expect(results[1]['benchmarks'][0]['vsBaselinePct'], 25.0);
      expect(results[2]['benchmarks'][0]['vsBaselinePct'], -25.0);
    });
  });
}
