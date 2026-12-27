import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/http_config.dart';
import 'package:dartmark/src/http_runner.dart';
import 'package:dartmark/src/orm_config.dart';
import 'package:dartmark/src/orm_runner.dart';
import 'package:dartmark/src/package.dart';
import 'package:dartmark/src/reactivity_config.dart';
import 'package:dartmark/src/reactivity_runner.dart';
import 'package:dartmark/src/validation_config.dart';
import 'package:yaml/yaml.dart';

class Executor {
  final List<String> validationConfigs;
  final List<String> httpConfigs;
  final List<String> ormConfigs;
  final List<String> reactivityConfigs;
  final String? httpScenariosPath;
  final Set<String> scenarioFilter;
  final bool quickHttp;

  Executor({
    this.validationConfigs = const [],
    this.httpConfigs = const [],
    this.ormConfigs = const [],
    this.reactivityConfigs = const [],
    this.httpScenariosPath = 'configs/http/scenarios.yaml',
    this.scenarioFilter = const {},
    this.quickHttp = false,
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
    if (reactivityConfigs.isNotEmpty) {
      await _runReactivity();
    }
  }

  /// Writes every benchmark track using one standardized envelope.
  void _writeTrackResults({
    required String outputPath,
    required String trackId,
    required List<Map<String, dynamic>> results,
    required List<Map<String, Object?>> packages,
    required Map<String, Object?> methodology,
    Map<String, Object?> extra = const {},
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
      ...extra,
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
    String? baselineFramework;

    final scenariosFile =
        httpScenariosPath != null ? File(httpScenariosPath!) : null;
    final allScenarios = (scenariosFile != null && scenariosFile.existsSync())
        ? HttpScenariosFile.fromYaml(scenariosFile).scenarios
        : const <HttpScenarioConfig>[];
    final activeScenarios = scenarioFilter.isEmpty
        ? allScenarios
        : allScenarios.where((s) => scenarioFilter.contains(s.id)).toList();

    for (final path in httpConfigs) {
      final configFile = File(path);
      if (!configFile.existsSync()) {
        print('HTTP config not found at $path, skipping');
        continue;
      }
      final config = HttpBenchmarkConfig.fromYaml(configFile);
      if (config.isBaseline) {
        baselineFramework = config.framework;
      }
      libraries.add({
        ...config.metadata.toMap(nameField: 'framework'),
        if (config.isBaseline) 'baseline': true,
      });
      final buildSize = await runner.build(config);

      if (activeScenarios.isEmpty) {
        final levels =
            quickHttp ? const [32] : config.load.concurrencyLevels;
        for (final concurrency in levels) {
          final benchmarkConfig = config.copyWith(
            load: config.load.copyWith(
              concurrency: concurrency,
              warmupSeconds: quickHttp ? 1 : config.load.warmupSeconds,
              durationSeconds: quickHttp ? 3 : config.load.durationSeconds,
            ),
          );
          print(
            'Starting HTTP benchmarks for ${config.framework} at concurrency $concurrency...',
          );
          final result =
              await runner.run(benchmarkConfig, prebuiltSize: buildSize);
          results.add(result.toMap());
        }
        continue;
      }

      for (final scenario in activeScenarios) {
        final scenarioConfig = config.withScenario(scenario);
        final levels =
            quickHttp ? const [32] : scenarioConfig.load.concurrencyLevels;
        for (final concurrency in levels) {
          final benchmarkConfig = scenarioConfig.copyWith(
            load: scenarioConfig.load.copyWith(
              concurrency: concurrency,
              warmupSeconds: quickHttp ? 1 : scenarioConfig.load.warmupSeconds,
              durationSeconds:
                  quickHttp ? 3 : scenarioConfig.load.durationSeconds,
            ),
          );
          print(
            'Starting HTTP [${scenario.id}] for ${config.framework} at concurrency $concurrency...',
          );
          final result = await runner.run(
            benchmarkConfig,
            prebuiltSize: buildSize,
            scenario: scenario,
          );
          results.add(result.toMap());
          print(
            'Completed HTTP [${scenario.id}] for ${config.framework} @ c=$concurrency: '
            '${result.rps.toStringAsFixed(0)} req/s, p99=${result.p99.toStringAsFixed(2)}ms, errors=${result.errors}',
          );
        }
      }
    }

    attachBaselineDeltas(results, baselineFramework: baselineFramework);

    print('All HTTP benchmarks completed.');
    _writeTrackResults(
      outputPath: 'docs/data/results-http.json',
      trackId: 'http',
      results: results,
      packages: libraries,
      extra: {
        if (baselineFramework != null) 'baselineFramework': baselineFramework,
        if (activeScenarios.isNotEmpty)
          'scenarios': activeScenarios.map((s) => s.toMetadataMap()).toList(),
      },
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

  Future<void> _runReactivity() async {
    final runner = ReactivityRunner();
    final results = <Map<String, dynamic>>[];
    final packages = <Map<String, Object?>>[];
    String? baselinePackage;

    for (final path in reactivityConfigs) {
      final configFile = File(path);
      if (!configFile.existsSync()) {
        print('Reactivity config not found at $path, skipping');
        continue;
      }
      final config = ReactivityBenchmarkConfig.fromYaml(configFile);
      if (config.isBaseline) {
        baselinePackage = config.name;
      }
      packages.add({
        ...config.metadata.toMap(nameField: 'name'),
        'paradigm': config.paradigm,
        if (config.isBaseline) 'baseline': true,
      });

      print('Starting reactivity benchmarks for ${config.name}...');
      final result = await runner.run(config, quick: quickHttp);
      results.add(result.toMap());
      print('Reactivity benchmarks for ${config.name} completed successfully.');
    }

    ReactivityRunner.attachBaselineDeltas(
      results,
      baselinePackage: baselinePackage,
    );

    print('All reactivity benchmarks completed.');
    _writeTrackResults(
      outputPath: 'docs/data/results-reactivity.json',
      trackId: 'reactivity',
      results: results,
      packages: packages,
      extra: {
        if (baselinePackage != null) 'baselinePackage': baselinePackage,
      },
      methodology: const {
        'runtime': 'AOT',
        'preflight': true,
        'warmupMs': 150,
        'rounds': 5,
        'roundMs': 150,
        'randomizedOrder': true,
        'memorySamplingMs': 250,
        'memoryMetric': 'active-load RSS & Linux VmHWM',
      },
    );
  }

  /// Annotates each HTTP result map with `vsBaselinePct` relative to the
  /// matching `(scenario, concurrency)` baseline entry.
  static void attachBaselineDeltas(
    List<Map<String, dynamic>> results, {
    String? baselineFramework,
  }) {
    final baselineByKey = <String, double>{};
    for (final r in results) {
      final isBase = r['isBaseline'] == true ||
          (baselineFramework != null && r['framework'] == baselineFramework);
      if (!isBase) continue;
      final key = '${r['scenario'] ?? ''}::${r['concurrency']}';
      final rps = (r['rps'] as num?)?.toDouble();
      if (rps != null && rps > 0) {
        baselineByKey[key] = rps;
      }
    }
    if (baselineByKey.isEmpty) return;

    for (final r in results) {
      final isBase = r['isBaseline'] == true ||
          (baselineFramework != null && r['framework'] == baselineFramework);
      if (isBase) {
        r['vsBaselinePct'] = 0.0;
        continue;
      }
      final key = '${r['scenario'] ?? ''}::${r['concurrency']}';
      final rps = (r['rps'] as num?)?.toDouble();
      if (rps == null) continue;
      final delta =
          HttpBenchmarkResult.computeVsBaselinePct(rps, baselineByKey[key]);
      if (delta != null) {
        r['vsBaselinePct'] = delta;
      }
    }
  }
}
