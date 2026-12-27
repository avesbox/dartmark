import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/executor.dart';
import 'package:dartmark/src/http_config.dart';
import 'package:dartmark/src/http_runner.dart';
import 'package:dartmark/src/orm_config.dart';
import 'package:dartmark/src/package.dart';
import 'package:dartmark/src/validation_config.dart';
import 'package:test/test.dart';

void main() {
  group('ProcessMemoryMonitor', () {
    test('parses VmRSS and VmHWM from Linux /proc/<pid>/status', () {
      const sample = '''
Name:\tserver.exe
State:\tS (sleeping)
VmPeak:\t   98432 kB
VmSize:\t   98432 kB
VmHWM:\t   31200 kB
VmRSS:\t   24576 kB
RssAnon:\t   18000 kB
''';
      final parsed = ProcessMemoryMonitor.parseLinuxProcStatus(sample);
      expect(parsed.rssBytes, 24576 * 1024);
      expect(parsed.hwmBytes, 31200 * 1024);
    });

    test('aggregates sampled RSS with kernel peak high-water mark', () {
      final summary = ProcessMemoryMonitor.aggregateSamples(
        [20 * 1024 * 1024, 24 * 1024 * 1024, 22 * 1024 * 1024],
        28 * 1024 * 1024,
      );
      expect(summary.avgBytes, 22 * 1024 * 1024);
      expect(summary.peakBytes, 28 * 1024 * 1024);
    });

    test('falls back to max sampled RSS when VmHWM is unavailable', () {
      final summary = ProcessMemoryMonitor.aggregateSamples(
        [18 * 1024 * 1024, 26 * 1024 * 1024],
        0,
      );
      expect(summary.avgBytes, 22 * 1024 * 1024);
      expect(summary.peakBytes, 26 * 1024 * 1024);
    });
  });

  group('Unified config metadata', () {
    test('parses validation, http, and orm configs through PackageMetadata',
        () {
      final validation =
          ValidationConfig.fromYaml(File('configs/validation/acanthis.yaml'));
      final http =
          HttpBenchmarkConfig.fromYaml(File('configs/http/serinus.yaml'));
      final orm = OrmBenchmarkConfig.fromYaml(File('configs/orm/loxia.yaml'));

      expect(validation.name, 'acanthis');
      expect(validation.metadata.homepage, 'https://acanthis.dev');
      expect(http.framework, 'serinus');
      expect(http.metadata.features, isNotEmpty);
      expect(orm.framework, 'loxia');
      expect(orm.metadata.toMap(nameField: 'framework')['framework'], 'loxia');
    });
  });

  group('HTTP scenarios and oha runner', () {
    test('parses shared HTTP scenarios and applies them onto framework config',
        () {
      final scenariosFile =
          HttpScenariosFile.fromYaml(File('configs/http/scenarios.yaml'));
      expect(
        scenariosFile.scenarios.map((s) => s.id),
        containsAll([
          'plaintext',
          'routing',
          'json_post',
          'large_json',
          'middleware',
          'error_400',
          'open_loop_p99',
        ]),
      );

      final base =
          HttpBenchmarkConfig.fromYaml(File('configs/http/serinus.yaml'));
      final jsonPost =
          scenariosFile.scenarios.firstWhere((s) => s.id == 'json_post');
      final applied = base.withScenario(jsonPost);

      expect(applied.http.method, 'POST');
      expect(applied.http.endpoint, '/api/v1/orders');
      expect(applied.load.bodyFile, 'configs/http/fixtures/order_payload.json');
      expect(applied.load.body, isNull);
      expect(applied.load.concurrencyLevels, [32, 128]);
    });

    test('builds oha args for POST bodyFile, urlsFile, and disableKeepAlive',
        () {
      final runner = HttpRunner();
      final base =
          HttpBenchmarkConfig.fromYaml(File('configs/http/dart_io.yaml'));
      final scenarios =
          HttpScenariosFile.fromYaml(File('configs/http/scenarios.yaml'))
              .scenarios;

      final postCfg =
          base.withScenario(scenarios.firstWhere((s) => s.id == 'json_post'));
      final postPrepared = runner.buildOhaArgs(postCfg, durationSeconds: 10);
      expect(postPrepared.args, containsAllInOrder(['-m', 'POST']));
      expect(postPrepared.args, contains('-D'));
      expect(postPrepared.args, isNot(contains('-r')));
      expect(postPrepared.tempUrlsFile, isNull);

      final routingCfg =
          base.withScenario(scenarios.firstWhere((s) => s.id == 'routing'));
      final routingPrepared =
          runner.buildOhaArgs(routingCfg, durationSeconds: 10);
      try {
        expect(routingPrepared.args, contains('--urls-from-file'));
        expect(routingPrepared.tempUrlsFile, isNotNull);
        final lines = routingPrepared.tempUrlsFile!.readAsLinesSync();
        expect(lines.length, greaterThanOrEqualTo(10));
        expect(lines.first, startsWith('http://127.0.0.1:8081/api/v1/orgs/'));
      } finally {
        routingPrepared.tempUrlsFile?.deleteSync();
      }

      final openLoopCfg = base.withScenario(
        scenarios.firstWhere((s) => s.id == 'open_loop_p99'),
      );
      final openLoopPrepared =
          runner.buildOhaArgs(openLoopCfg, durationSeconds: 10);
      expect(openLoopPrepared.args, containsAllInOrder(['-q', '2000']));
      expect(openLoopPrepared.args, contains('--latency-correction'));

      final churnCfg = base.copyWith(
        load: base.load.copyWith(disableKeepAlive: true),
      );
      final churnPrepared = runner.buildOhaArgs(churnCfg, durationSeconds: 10);
      expect(churnPrepared.args, contains('--disable-keepalive'));
    });

    test('parseOhaOutput honors expectedStatus and counts errorDistribution',
        () {
      final sampleOutput = jsonEncode({
        'summary': {
          'requestsPerSec': 12345.0,
          'sizePerSec': 512000.0,
          'average': 0.002,
        },
        'latencyPercentiles': {
          'p50': 0.001,
          'p95': 0.003,
          'p99': 0.006,
        },
        'statusCodeDistribution': {
          '400': 5000,
          '500': 2,
        },
        'errorDistribution': {
          'timeout': 3,
        },
      });

      final parsed = HttpRunner.parseOhaOutput(
        sampleOutput,
        expectedStatus: 400,
      );
      expect(parsed.rps, 12345.0);
      expect(parsed.errors, 5);
      expect(parsed.stability, closeTo(2.0, 0.0001));
    });

    test('marks dart_io as baseline and computes signed vsBaselinePct deltas',
        () {
      final dartIo =
          HttpBenchmarkConfig.fromYaml(File('configs/http/dart_io.yaml'));
      final serinus =
          HttpBenchmarkConfig.fromYaml(File('configs/http/serinus.yaml'));
      expect(dartIo.isBaseline, isTrue);
      expect(serinus.isBaseline, isFalse);

      final rows = <Map<String, dynamic>>[
        {
          'framework': 'dart_io',
          'isBaseline': true,
          'scenario': 'plaintext',
          'concurrency': 32,
          'rps': 10000.0,
        },
        {
          'framework': 'serinus',
          'scenario': 'plaintext',
          'concurrency': 32,
          'rps': 8500.0,
        },
        {
          'framework': 'dox',
          'scenario': 'plaintext',
          'concurrency': 32,
          'rps': 11250.0,
        },
      ];

      Executor.attachBaselineDeltas(rows, baselineFramework: 'dart_io');

      expect(rows[0]['vsBaselinePct'], 0.0);
      expect(rows[1]['vsBaselinePct'], -15.0);
      expect(rows[2]['vsBaselinePct'], 12.5);
    });
  });
}
