import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/package.dart';
import 'package:dartmark/src/reactivity_config.dart';

class ReactivityBenchmarkResult {
  final String package;
  final String paradigm;
  final bool isBaseline;
  final String version;
  final int memoryUsedBytes;
  final int avgMemoryUsedBytes;
  final int size;
  final List<Map<String, dynamic>> benchmarks;

  const ReactivityBenchmarkResult({
    required this.package,
    required this.paradigm,
    required this.isBaseline,
    required this.version,
    required this.memoryUsedBytes,
    required this.avgMemoryUsedBytes,
    required this.size,
    required this.benchmarks,
  });

  Map<String, dynamic> toMap() => {
        'package': package,
        'paradigm': paradigm,
        if (isBaseline) 'isBaseline': true,
        'version': version,
        'memoryUsedBytes': memoryUsedBytes,
        'avgMemoryUsedBytes': avgMemoryUsedBytes,
        'size': size,
        'benchmarks': benchmarks,
      };
}

class ReactivityRunner {
  Future<int> build(ReactivityBenchmarkConfig config) async {
    final pubGet = await Process.run(
      'dart',
      ['pub', 'get'],
      workingDirectory: config.projectPath,
    );
    if (pubGet.exitCode != 0) {
      throw StateError(
        'Dependency resolution failed for ${config.name}: ${pubGet.stderr}',
      );
    }

    final buildResult = await Process.run(
      config.build.command,
      config.build.args,
      workingDirectory: config.projectPath,
    );
    if (buildResult.exitCode != 0) {
      throw StateError(
        'Build failed for ${config.name}: ${buildResult.stderr}',
      );
    }

    final exe = _resolveExecutable(config);
    if (!exe.existsSync()) {
      throw StateError(
        'Expected compiled reactivity binary not found at: ${exe.path}',
      );
    }
    return exe.length();
  }

  File _resolveExecutable(ReactivityBenchmarkConfig config) {
    final path = '${config.projectPath}/${config.run.command}'
        .replaceAll('/', Platform.pathSeparator);
    final file = File(path);
    if (!file.existsSync() &&
        Platform.isWindows &&
        !path.toLowerCase().endsWith('.exe')) {
      final exeFile = File('$path.exe');
      if (exeFile.existsSync()) return exeFile;
    }
    return file;
  }

  Future<ReactivityBenchmarkResult> run(
    ReactivityBenchmarkConfig config, {
    bool quick = false,
  }) async {
    final buildSize = await build(config);
    final executablePath = _resolveExecutable(config).absolute.path;
    final runArgs = <String>[
      ...config.run.args,
      if (quick) '--quick',
    ];

    final process = await Process.start(
      executablePath,
      runArgs,
      workingDirectory: config.projectPath,
      runInShell: false,
    );

    final memoryMonitor = ProcessMemoryMonitor(process.pid);
    await memoryMonitor.start();

    final stdoutFuture = utf8.decoder.bind(process.stdout).join();
    final stderrFuture = utf8.decoder.bind(process.stderr).join();
    final exitCode = await process.exitCode;
    final memSummary = await memoryMonitor.stop();

    final stdoutStr = await stdoutFuture;
    final stderrStr = await stderrFuture;

    if (exitCode != 0) {
      throw StateError(
        'Reactivity benchmark failed for ${config.name} (exit $exitCode): $stderrStr',
      );
    }

    final benchmarks = parseBenchmarkLines(stdoutStr);
    if (benchmarks.isEmpty) {
      throw StateError(
        'Reactivity benchmark for ${config.name} emitted no results.',
      );
    }

    return ReactivityBenchmarkResult(
      package: config.name,
      paradigm: config.paradigm,
      isBaseline: config.isBaseline,
      version: config.version ?? 'unknown',
      memoryUsedBytes: memSummary.peakBytes,
      avgMemoryUsedBytes: memSummary.avgBytes,
      size: buildSize,
      benchmarks: benchmarks,
    );
  }

  static List<Map<String, dynamic>> parseBenchmarkLines(String stdoutStr) {
    final rows = <Map<String, dynamic>>[];
    for (final rawLine in stdoutStr.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || !line.startsWith('{')) continue;
      final decoded = jsonDecode(line);
      if (decoded is Map<String, dynamic>) {
        rows.add({
          'name': decoded['name'],
          'glitchFree': decoded['glitchFree'] ?? true,
          'warningMessage': decoded['warningMessage'],
          'avgScore': decoded['avgScore'],
          'stdDevPercentage': decoded['stdDevPercentage'],
          'stdDev': decoded['stdDev'],
          'avgTime': decoded['avgTime'],
          'minTime': decoded['minTime'],
          'maxTime': decoded['maxTime'],
          'p50Time': decoded['p50Time'],
          'p75Time': decoded['p75Time'],
          'p95Time': decoded['p95Time'],
          'p99Time': decoded['p99Time'],
        });
      }
    }
    return rows;
  }

  /// Annotates each non-baseline benchmark entry with `vsBaselinePct`
  /// relative to the matching scenario score of the baseline package.
  static void attachBaselineDeltas(
    List<Map<String, dynamic>> results, {
    String? baselinePackage,
  }) {
    final baselineScores = <String, double>{};
    for (final pkg in results) {
      final isBase = pkg['isBaseline'] == true ||
          (baselinePackage != null && pkg['package'] == baselinePackage);
      if (!isBase) continue;
      for (final b in (pkg['benchmarks'] as List? ?? const [])) {
        if (b is Map<String, dynamic>) {
          final name = b['name'] as String?;
          final score = (b['avgScore'] as num?)?.toDouble();
          if (name != null && score != null && score > 0) {
            baselineScores[name] = score;
          }
        }
      }
    }
    if (baselineScores.isEmpty) return;

    for (final pkg in results) {
      final isBase = pkg['isBaseline'] == true ||
          (baselinePackage != null && pkg['package'] == baselinePackage);
      for (final b in (pkg['benchmarks'] as List? ?? const [])) {
        if (b is! Map<String, dynamic>) continue;
        if (isBase) {
          b['vsBaselinePct'] = 0.0;
          continue;
        }
        final name = b['name'] as String?;
        final score = (b['avgScore'] as num?)?.toDouble();
        final baseScore = name != null ? baselineScores[name] : null;
        if (score != null && baseScore != null && baseScore > 0) {
          final pct = ((score - baseScore) / baseScore) * 100.0;
          b['vsBaselinePct'] = double.parse(pct.toStringAsFixed(2));
        }
      }
    }
  }
}
