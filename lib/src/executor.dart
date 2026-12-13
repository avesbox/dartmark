import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/http_config.dart';
import 'package:dartmark/src/http_runner.dart';
import 'package:dartmark/src/orm_config.dart';
import 'package:dartmark/src/orm_runner.dart';
import 'package:dartmark/src/package.dart';
import 'package:dartmark/src/validation_config.dart';
import 'package:yaml/yaml.dart';

class Executor {
  final List<String> validationConfigs;
  final List<String> httpConfigs;
  final List<String> ormConfigs;

  Executor({
    this.validationConfigs = const [],
    this.httpConfigs = const [],
    this.ormConfigs = const [],
  });

  Future<void> execute() async {
    if (validationConfigs.isNotEmpty) {
      await _runValidation();
    }
    if (httpConfigs.isNotEmpty) {
      await _runHttp();
    }
    if (ormConfigs.isNotEmpty) {
      await _runOrm();
    }
  }

  /// Writes every benchmark track using one standardized envelope.
  void _writeTrackResults({
    required String outputPath,
    required String trackId,
    required List<Map<String, dynamic>> results,
    required List<Map<String, Object?>> packages,
    required Map<String, Object?> methodology,
    String? cpu,
    String? memory,
    String? system,
  }) {
    final env = collectHostEnvironment();
    final file = File(outputPath);
    if (file.existsSync()) {
      file.deleteSync();
    }
    file.createSync(recursive: true);
    file.writeAsStringSync(jsonEncode({
      'id': trackId,
      'standardVersion': kBenchmarkStandardVersion,
      'methodology': methodology,
      'date': DateTime.now().toIso8601String(),
      'dart': Platform.version,
      'cpu': cpu ?? env.cpu,
      'memory': memory ?? env.memory,
      'system': system ?? env.system,
      'packages': packages,
      'results': results,
    }));
  }

  Future<void> _runValidation() async {
    final List<Map<String, dynamic>> rawResults = [];
    final packages = <Map<String, Object?>>[];
    final yaml = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    final pubspec = yaml.nodes['dependencies']?.value;

    for (final path in validationConfigs) {
      final configFile = File(path);
      if (!configFile.existsSync()) {
        print('Validation config not found at $path, skipping');
        continue;
      }
      final config = ValidationConfig.fromYaml(configFile);
      final version = pubspec[config.name]?.toString() ?? 'unknown';
      packages.add(config.metadata.toMap(resolvedVersion: version));

      print('Starting benchmarks for ${config.name}...');
      final exeFile = File('bin/${config.name}.exe');
      final compile = await Process.run(
        'dart',
        ['compile', 'exe', 'lib/src/${config.name}.dart', '-o', exeFile.path],
      );
      if (compile.exitCode != 0) {
        throw StateError('Error compiling ${config.name}: ${compile.stderr}');
      }
      final ProcessResult benchProcess;
      try {
        benchProcess = await Process.run(exeFile.path, []);
      } finally {
        if (exeFile.existsSync()) {
          exeFile.deleteSync();
        }
      }
      if (benchProcess.exitCode != 0) {
        throw StateError(
          'Error running benchmarks for ${config.name}: ${benchProcess.stderr}',
        );
      }
      print('Benchmarks for ${config.name} completed successfully.');
      final data = benchProcess.stdout as String;
      for (final rawLine in data.split('\n')) {
        final line = rawLine.trim();
        if (line.isNotEmpty) {
          rawResults.add(jsonDecode(line) as Map<String, dynamic>);
        }
      }
    }

    final mappedResults = <Map<String, dynamic>>[];
    for (final result in rawResults) {
      final hasPackageAlready =
          mappedResults.any((r) => r['package'] == result['group']);
      if (!hasPackageAlready) {
        final packageResults =
            rawResults.where((r) => r['group'] == result['group']).toList();
        mappedResults.add({
          'package': result['group'],
          'benchmarks': [
            for (final r in packageResults)
              {
                'name': r['name'],
                'warningMessage': r['warningMessage'],
                'avgScore': r['avgScore'],
                'avgScorePerSecond': r['avgScorePerSecond'],
                'stdDevPercentage': r['stdDevPercentage'],
                'stdDev': r['stdDev'],
                'best': r['best'],
                'differenceFromBest': r['differenceFromBest'],
                'worst': r['worst'],
                'avgTime': r['avgTime'],
                'minTime': r['minTime'],
                'maxTime': r['maxTime'],
                'p50Time': r['p50Time'],
                'p75Time': r['p75Time'],
                'p95Time': r['p95Time'],
                'p99Time': r['p99Time'],
                'p999Time': r['p999Time'],
              }
          ],
          'version': pubspec[result['group']]?.toString() ?? 'unknown',
        });
      }
    }

    _writeTrackResults(
      outputPath: 'docs/data/results.json',
      trackId: 'validation',
      results: mappedResults,
      packages: packages,
      cpu: rawResults.map((e) => e['cpu'] as String?).nonNulls.firstOrNull,
      memory:
          rawResults.map((e) => e['memory'] as String?).nonNulls.firstOrNull,
      system:
          rawResults.map((e) => e['system'] as String?).nonNulls.firstOrNull,
      methodology: const {
        'runtime': 'AOT',
        'preflight': true,
        'warmupMs': 150,
        'rounds': 5,
        'roundMs': 150,
        'randomizedOrder': true,
      },
    );
  }

  Future<void> _runHttp() async {
    final runner = HttpRunner();
    final results = <Map<String, dynamic>>[];
    final libraries = <Map<String, Object?>>[];

    for (final path in httpConfigs) {
      final configFile = File(path);
      if (!configFile.existsSync()) {
        print('HTTP config not found at $path, skipping');
        continue;
      }
      final config = HttpBenchmarkConfig.fromYaml(configFile);
      libraries.add(config.metadata.toMap(nameField: 'framework'));
      final buildSize = await runner.build(config);
      for (final concurrency in config.load.concurrencyLevels) {
        final benchmarkConfig = config.copyWith(
          load: config.load.copyWith(concurrency: concurrency),
        );
        print(
          'Starting HTTP benchmarks for ${config.framework} at concurrency $concurrency...',
        );
        final result =
            await runner.run(benchmarkConfig, prebuiltSize: buildSize);
        results.add(result.toMap());
        print(
          'HTTP benchmarks for ${config.framework} at concurrency $concurrency completed successfully.',
        );
      }
    }

    print('All HTTP benchmarks completed.');
    _writeTrackResults(
      outputPath: 'docs/data/results-http.json',
      trackId: 'http',
      results: results,
      packages: libraries,
      methodology: const {
        'runtime': 'AOT',
        'preflight': true,
        'tool': 'oha 1.13.0',
        'memorySamplingMs': 250,
        'memoryMetric': 'active-load RSS & Linux VmHWM',
      },
    );
  }

  Future<void> _runOrm() async {
    final runner = OrmRunner();
    final results = <Map<String, dynamic>>[];
    final libraries = <Map<String, Object?>>[];

    for (final path in ormConfigs) {
      final configFile = File(path);
      if (!configFile.existsSync()) {
        print('ORM config not found at $path, skipping');
        continue;
      }
      final config = OrmBenchmarkConfig.fromYaml(configFile);
      libraries.add(config.metadata.toMap(nameField: 'framework'));
      print('Starting ORM benchmarks for ${config.framework}...');
      final result = await runner.run(config);
      results.add(result.toMap());
      print('ORM benchmarks for ${config.framework} completed successfully.');
    }

    print('All ORM benchmarks completed.');
    _writeTrackResults(
      outputPath: 'docs/data/results-orm.json',
      trackId: 'orm',
      results: results,
      packages: libraries,
      methodology: const {
        'runtime': 'AOT',
        'preflight': true,
        'warmup': true,
        'memorySamplingMs': 250,
        'memoryMetric': 'active-load RSS & Linux VmHWM',
      },
    );
  }
}
