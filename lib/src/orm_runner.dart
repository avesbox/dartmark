import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/orm_config.dart';
import 'package:dartmark/src/package.dart';

class OrmBenchmarkResult {
  final String framework;
  final int durationMs;
  final int exitCode;
  final String? version;
  final int memoryUsedBytes;
  final int avgMemoryUsedBytes;
  final int size;
  final Map<String, dynamic> metrics;
  final Map<String, dynamic> environment;

  OrmBenchmarkResult({
    required this.framework,
    required this.durationMs,
    required this.exitCode,
    required this.version,
    required this.memoryUsedBytes,
    required this.avgMemoryUsedBytes,
    required this.size,
    required this.metrics,
    required this.environment,
  });

  Map<String, dynamic> toMap() => {
        'framework': framework,
        'durationMs': durationMs,
        'exitCode': exitCode,
        'version': version ?? 'unknown',
        'memoryUsedBytes': memoryUsedBytes,
        'avgMemoryUsedBytes': avgMemoryUsedBytes,
        'size': size,
        ...environment,
        ...metrics,
      };
}

class OrmRunner {
  Future<OrmBenchmarkResult> run(OrmBenchmarkConfig config) async {
    final buildSize = await _build(config);

    final stopwatch = Stopwatch()..start();
    final process = await Process.start(
      config.run.command,
      config.run.args,
      workingDirectory: config.projectPath,
      environment: {
        ...Platform.environment,
        ...config.run.env,
      },
      runInShell: false,
    );

    final memoryMonitor = ProcessMemoryMonitor(process.pid);
    await memoryMonitor.start();

    final stdoutFuture = utf8.decoder.bind(process.stdout).join();
    final stderrFuture = utf8.decoder.bind(process.stderr).join();
    final exitCode = await process.exitCode;
    final memSummary = await memoryMonitor.stop();
    stopwatch.stop();

    final stdout = await stdoutFuture;
    final stderr = await stderrFuture;

    if (exitCode != 0) {
      throw StateError('ORM benchmark failed: $stderr');
    }

    return OrmBenchmarkResult(
      framework: config.framework,
      durationMs: stopwatch.elapsedMilliseconds,
      exitCode: exitCode,
      version: config.version,
      memoryUsedBytes: memSummary.peakBytes,
      avgMemoryUsedBytes: memSummary.avgBytes,
      size: buildSize,
      metrics: _parseMetrics(stdout),
      environment: _collectEnvironment(),
    );
  }

  Future<int> _build(OrmBenchmarkConfig config) async {
    final pubGet = await Process.run(
      'dart',
      ['pub', 'get'],
      workingDirectory: config.projectPath,
    );

    if (pubGet.exitCode != 0) {
      throw StateError('Dependency resolution failed: ${pubGet.stderr}');
    }

    final build = await Process.run(
      config.build.command,
      config.build.args,
      workingDirectory: config.projectPath,
    );

    if (build.exitCode != 0) {
      throw StateError('Build failed: ${build.stderr}');
    }

    final executable = File(
      '${config.projectPath}/${config.run.command}'
          .replaceAll('/', Platform.pathSeparator),
    );
    return executable.existsSync() ? executable.lengthSync() : 0;
  }

  Map<String, dynamic> _parseMetrics(String stdout) {
    final trimmed = stdout.trim();
    if (trimmed.isEmpty) {
      return const <String, dynamic>{};
    }

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {}

    final events = <Map<String, dynamic>>[];
    for (final rawLine in trimmed.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      try {
        final decoded = jsonDecode(line);
        if (decoded is Map<String, dynamic>) {
          events.add(decoded);
        }
      } catch (_) {}
    }

    if (events.isEmpty) {
      return {'output': trimmed};
    }
    if (events.length == 1) {
      return events.first;
    }

    final merged = <String, dynamic>{};
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final key = event['name'] as String? ?? 'event_$i';
      merged[key] = event;
    }
    return merged;
  }

  Map<String, dynamic> _collectEnvironment() {
    final env = collectHostEnvironment();
    return {
      'cpu': env.cpu,
      'system': env.system,
      'memory': env.memory,
    };
  }
}
