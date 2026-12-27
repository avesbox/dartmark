import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartmark/src/http_config.dart';
import 'package:dartmark/src/package.dart';

class HttpBenchmarkResult {
  final String framework;
  final bool isBaseline;
  final double? vsBaselinePct;
  final String scenario;
  final String scenarioName;
  final String method;
  final int coldStartMs;
  final double rps;
  final double p50;
  final double p95;
  final double p99;
  final double latency;
  final double stability;
  final int errors;
  final int concurrency;
  final int durationSeconds;
  final int? requests;
  final String? version;
  final Map<String, dynamic> environment;
  final String endpoint;
  final int size;
  final double cpuUtilization;
  final double throughput;
  final int memoryUsedBytes;
  final int avgMemoryUsedBytes;
  final int idleMemoryBytes;

  HttpBenchmarkResult({
    required this.framework,
    this.isBaseline = false,
    this.vsBaselinePct,
    required this.scenario,
    required this.scenarioName,
    required this.method,
    required this.coldStartMs,
    required this.rps,
    required this.p50,
    required this.p95,
    required this.p99,
    required this.latency,
    required this.stability,
    required this.errors,
    required this.concurrency,
    required this.durationSeconds,
    required this.requests,
    required this.version,
    required this.environment,
    required this.endpoint,
    required this.memoryUsedBytes,
    required this.avgMemoryUsedBytes,
    required this.idleMemoryBytes,
    required this.size,
    required this.cpuUtilization,
    required this.throughput,
  });

  /// Computes signed percentage gain/loss in RPS relative to [baselineRps]
  /// (e.g. `+12.5` means 12.5% faster than baseline; `-15.0` means 15% slower).
  static double? computeVsBaselinePct(double rps, double? baselineRps) {
    if (baselineRps == null || baselineRps <= 0) return null;
    final pct = ((rps - baselineRps) / baselineRps) * 100.0;
    return double.parse(pct.toStringAsFixed(2));
  }

  Map<String, dynamic> toMap() => {
        'framework': framework,
        if (isBaseline) 'isBaseline': true,
        if (vsBaselinePct != null) 'vsBaselinePct': vsBaselinePct,
        'scenario': scenario,
        'scenarioName': scenarioName,
        'method': method,
        'endpoint': endpoint,
        'coldStartMs': coldStartMs,
        'rps': rps,
        'p50': p50,
        'p95': p95,
        'p99': p99,
        'latency': latency,
        'stability': stability,
        'errors': errors,
        'concurrency': concurrency,
        'durationSeconds': durationSeconds,
        'cpuUtilization': cpuUtilization,
        'requests': requests,
        'version': version ?? 'unknown',
        'throughput': throughput,
        'memoryUsedBytes': memoryUsedBytes,
        'avgMemoryUsedBytes': avgMemoryUsedBytes,
        'idleMemoryBytes': idleMemoryBytes,
        'size': size,
        ...environment,
      };
}

class HttpRunner {
  Future<int> build(HttpBenchmarkConfig config) async {
    final pubGet = await Process.run(
      'dart',
      ['pub', 'get'],
      workingDirectory: config.projectPath,
    );

    if (pubGet.exitCode != 0) {
      throw StateError('Dependency resolution failed: ${pubGet.stderr}');
    }

    final result = await Process.run(
      config.build.command,
      config.build.args,
      workingDirectory: config.projectPath,
    );
    if (result.exitCode != 0) {
      throw StateError('Build failed: ${result.stderr}');
    }
    final compiledFile = _resolveExecutable(config);
    if (!compiledFile.existsSync()) {
      throw StateError(
        'Expected compiled server executable not found at: ${compiledFile.path}',
      );
    }
    return compiledFile.length();
  }

  File _resolveExecutable(HttpBenchmarkConfig config) {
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

  File _resolveFixtureFile(String relativeOrAbsolutePath) {
    final normalized =
        relativeOrAbsolutePath.replaceAll('/', Platform.pathSeparator);
    final file = File(normalized);
    if (!file.existsSync()) {
      throw StateError('Fixture file not found at: ${file.absolute.path}');
    }
    return file.absolute;
  }

  Future<HttpBenchmarkResult> run(
    HttpBenchmarkConfig config, {
    int? prebuiltSize,
    HttpScenarioConfig? scenario,
  }) async {
    final buildSize = prebuiltSize ?? await build(config);
    final coldStartWatch = Stopwatch()..start();
    final server = await _startServer(config);
    try {
      final coldStartMs = await _waitForReady(config, coldStartWatch);
      final idleMemoryBytes =
          (await ProcessMemoryMonitor.readProcessMemory(server.pid)).rssBytes;
      await _verifyEndpoint(config, scenario: scenario);
      await _warmup(config);
      return await _execute(
        config,
        coldStartMs,
        server.pid,
        buildSize,
        idleMemoryBytes,
        scenario: scenario,
      );
    } finally {
      await _stopServer(server, config);
    }
  }

  Future<Process> _startServer(HttpBenchmarkConfig config) async {
    final executablePath = _resolveExecutable(config).absolute.path;

    if (!File(executablePath).existsSync()) {
      throw StateError('Server executable not found at: $executablePath');
    }

    final process = await Process.start(
      executablePath,
      config.run.args,
      workingDirectory: config.projectPath,
      environment: {
        ...Platform.environment,
        ...config.run.env,
      },
      mode: ProcessStartMode.detachedWithStdio,
    );

    process.stdout.listen((_) {});
    process.stderr.listen((_) {});

    return process;
  }

  Future<int> _waitForReady(
    HttpBenchmarkConfig config,
    Stopwatch coldStartWatch,
  ) async {
    final uri =
        Uri.parse('${config.http.baseUrl}${config.http.waitForReady.path}');
    final timeout = Duration(seconds: config.http.waitForReady.timeoutSeconds);
    final interval =
        Duration(milliseconds: config.http.waitForReady.intervalMillis);
    final started = DateTime.now();
    final client = HttpClient();
    try {
      while (DateTime.now().difference(started) < timeout) {
        try {
          final request = await client.getUrl(uri);
          final response = await request.close();
          if (response.statusCode >= 200 && response.statusCode < 500) {
            await response.drain();
            coldStartWatch.stop();
            return coldStartWatch.elapsedMilliseconds;
          }
        } catch (_) {}
        await Future.delayed(interval);
      }
      throw StateError(
        'Server did not become ready within ${timeout.inSeconds} seconds.',
      );
    } finally {
      client.close();
    }
  }

  /// Preflight check: verify the benchmarked endpoint matches expected status,
  /// headers, and response payload before timing starts.
  Future<void> _verifyEndpoint(
    HttpBenchmarkConfig config, {
    HttpScenarioConfig? scenario,
  }) async {
    final uri = Uri.parse('${config.http.baseUrl}${config.http.endpoint}');
    final client = HttpClient()
      ..connectionTimeout = Duration(seconds: config.load.timeoutSeconds);
    try {
      final request = await client.openUrl(config.http.method, uri);
      for (final header in config.load.headers) {
        final sep = header.indexOf(':');
        if (sep != -1) {
          request.headers.set(
            header.substring(0, sep).trim(),
            header.substring(sep + 1).trim(),
          );
        }
      }

      List<int>? bodyBytes;
      if (config.load.bodyFile != null) {
        bodyBytes = await _resolveFixtureFile(config.load.bodyFile!).readAsBytes();
      } else if (config.load.body != null) {
        bodyBytes = utf8.encode(config.load.body!);
      }
      if (bodyBytes != null) {
        request.contentLength = bodyBytes.length;
        request.add(bodyBytes);
      }

      final response = await request.close();
      final responseBytes = await response.fold<List<int>>(
        <int>[],
        (buffer, chunk) => buffer..addAll(chunk),
      );
      final responseBody = utf8.decode(responseBytes);

      final expectedStatus = scenario?.expectedStatus ?? HttpStatus.ok;
      if (response.statusCode != expectedStatus) {
        throw StateError(
          '${config.framework} [${scenario?.id ?? 'default'}] preflight failed on '
          '${config.http.method} ${config.http.endpoint}: '
          'expected HTTP $expectedStatus, got HTTP ${response.statusCode} ($responseBody)',
        );
      }

      if (scenario != null) {
        if (scenario.minBodyBytes != null &&
            responseBytes.length < scenario.minBodyBytes!) {
          throw StateError(
            '${config.framework} [${scenario.id}] preflight response too small: '
            'expected >= ${scenario.minBodyBytes} bytes, got ${responseBytes.length}',
          );
        }
        if (scenario.expectedBody != null &&
            responseBody != scenario.expectedBody) {
          throw StateError(
            '${config.framework} [${scenario.id}] preflight body mismatch: '
            'expected "${scenario.expectedBody}", got "$responseBody"',
          );
        }
        if (scenario.expectedJson != null) {
          final actual = jsonDecode(responseBody);
          if (!_jsonDeepEquals(actual, scenario.expectedJson)) {
            throw StateError(
              '${config.framework} [${scenario.id}] preflight JSON mismatch: '
              'expected ${jsonEncode(scenario.expectedJson)}, got ${jsonEncode(actual)}',
            );
          }
        }
        if (scenario.expectedJsonFields != null) {
          final actual = jsonDecode(responseBody);
          if (actual is! Map) {
            throw StateError(
              '${config.framework} [${scenario.id}] preflight expected JSON object, '
              'got ${actual.runtimeType}',
            );
          }
          for (final entry in scenario.expectedJsonFields!.entries) {
            if (!_jsonDeepEquals(actual[entry.key], entry.value)) {
              throw StateError(
                '${config.framework} [${scenario.id}] preflight field "${entry.key}" mismatch: '
                'expected ${jsonEncode(entry.value)}, got ${jsonEncode(actual[entry.key])}',
              );
            }
          }
        }
        for (final entry in scenario.expectedHeaders.entries) {
          final actualHeader = response.headers.value(entry.key);
          if (entry.value == '*') {
            if (actualHeader == null || actualHeader.trim().isEmpty) {
              throw StateError(
                '${config.framework} [${scenario.id}] preflight missing expected header "${entry.key}"',
              );
            }
          } else if (actualHeader != entry.value) {
            throw StateError(
              '${config.framework} [${scenario.id}] preflight header "${entry.key}" mismatch: '
              'expected "${entry.value}", got "$actualHeader"',
            );
          }
        }
      } else if (config.load.body != null &&
          config.load.body!.trim().startsWith('{')) {
        final expected = jsonDecode(config.load.body!);
        final actual = jsonDecode(responseBody);
        if (!_jsonDeepEquals(actual, expected)) {
          throw StateError(
            '${config.framework} preflight payload mismatch: '
            'expected ${jsonEncode(expected)}, got ${jsonEncode(actual)}',
          );
        }
      }
    } finally {
      client.close();
    }
  }

  Future<void> _warmup(HttpBenchmarkConfig config) async {
    if (config.load.warmupSeconds <= 0) {
      return;
    }
    await _runOha(
      config,
      durationSeconds: config.load.warmupSeconds,
      label: 'warmup',
    );
  }

  Future<HttpBenchmarkResult> _execute(
    HttpBenchmarkConfig config,
    int coldStartMs,
    int serverPid,
    int buildSize,
    int idleMemoryBytes, {
    HttpScenarioConfig? scenario,
  }) async {
    final cpuBefore = await _getProcessCpuTicks(serverPid);
    final wallBefore = DateTime.now();

    final memoryMonitor = ProcessMemoryMonitor(serverPid);
    await memoryMonitor.start();

    final _OhaRunResult output;
    final ({int peakBytes, int avgBytes}) memSummary;
    try {
      output = await _runOha(
        config,
        durationSeconds: config.load.durationSeconds,
        requests: config.load.requests,
        label: 'main',
      );
    } finally {
      memSummary = await memoryMonitor.stop();
    }

    final cpuAfter = await _getProcessCpuTicks(serverPid);
    final wallAfter = DateTime.now();

    final expectedStatus = scenario?.expectedStatus ?? HttpStatus.ok;
    final parsed = parseOhaOutput(
      output.stdout,
      expectedStatus: expectedStatus,
    );
    final environment = _collectEnvironment();

    final wallElapsedMs = wallAfter.difference(wallBefore).inMilliseconds;
    double cpuUtilization = 0.0;
    if (cpuBefore != null && cpuAfter != null && wallElapsedMs > 0) {
      final cpuMs = cpuAfter - cpuBefore;
      final normalizedWallMs = wallElapsedMs * Platform.numberOfProcessors;
      cpuUtilization = (cpuMs / normalizedWallMs) * 100.0;
    }
    cpuUtilization = cpuUtilization.clamp(0, 100).toDouble();

    return HttpBenchmarkResult(
      framework: config.framework,
      isBaseline: config.isBaseline,
      scenario: scenario?.id ?? 'echo',
      scenarioName: scenario?.name ?? 'JSON Echo',
      method: config.http.method,
      endpoint: '${config.http.baseUrl}${config.http.endpoint}',
      coldStartMs: coldStartMs,
      rps: parsed.rps,
      p50: parsed.p50 * 1000,
      p95: parsed.p95 * 1000,
      p99: parsed.p99 * 1000,
      errors: parsed.errors,
      latency: parsed.latency * 1000,
      stability: parsed.stability,
      concurrency: config.load.concurrency,
      durationSeconds: config.load.durationSeconds,
      requests: config.load.requests,
      version: config.version,
      environment: environment,
      memoryUsedBytes: memSummary.peakBytes,
      avgMemoryUsedBytes: memSummary.avgBytes,
      idleMemoryBytes: idleMemoryBytes,
      size: buildSize,
      throughput: parsed.throughput,
      cpuUtilization: double.parse(cpuUtilization.toStringAsFixed(2)),
    );
  }

  /// Builds CLI arguments for `oha`, returning any temp file that must be
  /// cleaned up after the run (used when resolving relative paths in `urlsFile`).
  ({List<String> args, File? tempUrlsFile}) buildOhaArgs(
    HttpBenchmarkConfig config, {
    required int durationSeconds,
    int? requests,
  }) {
    final args = <String>[];
    if (requests != null && requests > 0) {
      args.addAll(['-n', '$requests']);
    } else {
      args.addAll(['-z', '${durationSeconds}s', '-w']);
    }
    args.addAll(['-c', '${config.load.concurrency}']);
    if (config.load.timeoutSeconds > 0) {
      args.addAll(['-t', '${config.load.timeoutSeconds}s']);
    }
    if (config.http.method != 'GET') {
      args.addAll(['-m', config.http.method]);
    }
    if (config.load.disableKeepAlive) {
      args.add('--disable-keepalive');
    }
    if (config.load.rateLimitQps != null && config.load.rateLimitQps! > 0) {
      args.addAll(['-q', '${config.load.rateLimitQps}']);
      if (config.load.latencyCorrection) {
        args.add('--latency-correction');
      }
    }
    for (final header in config.load.headers) {
      args.addAll(['-H', header]);
    }
    if (config.load.bodyFile != null) {
      final absBodyFile = _resolveFixtureFile(config.load.bodyFile!);
      args.addAll(['-D', absBodyFile.path]);
    } else if (config.load.body != null) {
      args.addAll(['-d', config.load.body!]);
    }
    args.add('--no-tui');
    args.addAll(config.oha.extraArgs);

    File? tempUrlsFile;
    if (config.load.urlsFile != null) {
      final sourceFile = _resolveFixtureFile(config.load.urlsFile!);
      final lines = sourceFile
          .readAsLinesSync()
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty && !line.startsWith('#'))
          .map((line) => line.startsWith('http://') || line.startsWith('https://')
              ? line
              : '${config.http.baseUrl}$line')
          .toList();
      tempUrlsFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'dartmark_urls_${pid}_${DateTime.now().microsecondsSinceEpoch}.txt',
      )..writeAsStringSync('${lines.join('\n')}\n');
      args.add('--urls-from-file');
      args.add(tempUrlsFile.path);
    } else {
      args.add('${config.http.baseUrl}${config.http.endpoint}');
    }

    return (args: args, tempUrlsFile: tempUrlsFile);
  }

  Future<_OhaRunResult> _runOha(
    HttpBenchmarkConfig config, {
    required int durationSeconds,
    int? requests,
    required String label,
  }) async {
    final prepared = buildOhaArgs(
      config,
      durationSeconds: durationSeconds,
      requests: requests,
    );
    try {
      ProcessResult result = await Process.run(
        config.oha.binaryPath,
        [...prepared.args, '--output-format', 'json'],
        runInShell: false,
        workingDirectory: config.projectPath,
      );

      if (result.exitCode != 0 &&
          (result.stderr as String)
              .contains("unexpected argument '--output-format'")) {
        result = await Process.run(
          config.oha.binaryPath,
          [...prepared.args, '--json'],
          runInShell: false,
          workingDirectory: config.projectPath,
        );
      }

      if (result.exitCode != 0) {
        throw StateError('oha $label run failed: ${result.stderr}');
      }
      return _OhaRunResult(
        result.stdout as String,
        result.stderr as String,
        result.exitCode,
      );
    } finally {
      if (prepared.tempUrlsFile != null && prepared.tempUrlsFile!.existsSync()) {
        try {
          prepared.tempUrlsFile!.deleteSync();
        } catch (_) {}
      }
    }
  }

  Future<void> _stopServer(Process process, HttpBenchmarkConfig config) async {
    try {
      await _signalProcessTree(process.pid, force: false);
      await process.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      try {
        await _signalProcessTree(process.pid, force: true);
        await process.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        // best effort
      }
    }
  }

  Future<void> _signalProcessTree(int pid, {required bool force}) async {
    if (Platform.isWindows) {
      final args = <String>['/PID', '$pid', '/T'];
      if (force) {
        args.add('/F');
      }
      await Process.run('taskkill', args);
      return;
    }

    final childSignal = force ? '-KILL' : '-TERM';
    final parentSignal = force ? ProcessSignal.sigkill : ProcessSignal.sigterm;

    try {
      await Process.run('pkill', [childSignal, '-P', '$pid']);
    } catch (_) {
      // pkill may not be available; continue with parent signal
    }

    Process.killPid(pid, parentSignal);
  }

  /// Returns total CPU time (user + system) in milliseconds for [pid],
  /// or null if it cannot be determined.
  Future<double?> _getProcessCpuTicks(int pid) async {
    final statFile = File('/proc/$pid/stat');
    if (statFile.existsSync()) {
      try {
        final contents = await statFile.readAsString();
        final closeParen = contents.lastIndexOf(')');
        if (closeParen != -1) {
          final fields = contents.substring(closeParen + 2).trim().split(' ');
          if (fields.length > 12) {
            final utime = int.tryParse(fields[11]);
            final stime = int.tryParse(fields[12]);
            if (utime != null && stime != null) {
              return (utime + stime) * (1000 / 100);
            }
          }
        }
      } catch (_) {}
    }

    try {
      final result = await Process.run('ps', ['-o', 'cputime=', '-p', '$pid']);
      if (result.exitCode == 0) {
        final raw = (result.stdout as String).trim();
        return _parsePsCpuTime(raw);
      }
    } catch (_) {}
    return null;
  }

  double? _parsePsCpuTime(String raw) {
    if (raw.isEmpty) return null;
    double days = 0;
    var rest = raw;

    if (rest.contains('-')) {
      final parts = rest.split('-');
      days = double.tryParse(parts[0]) ?? 0;
      rest = parts[1];
    }

    final segments = rest.split(':');
    if (segments.length < 2) return null;

    double hours = 0;
    double minutes = 0;
    double seconds = 0;

    if (segments.length == 3) {
      hours = double.tryParse(segments[0]) ?? 0;
      minutes = double.tryParse(segments[1]) ?? 0;
      seconds = double.tryParse(segments[2]) ?? 0;
    } else {
      minutes = double.tryParse(segments[0]) ?? 0;
      seconds = double.tryParse(segments[1]) ?? 0;
    }

    return ((days * 86400) + (hours * 3600) + (minutes * 60) + seconds) * 1000;
  }

  static OhaParsed parseOhaOutput(
    String stdout, {
    int expectedStatus = HttpStatus.ok,
  }) {
    final json = jsonDecode(stdout) as Map<String, dynamic>;
    final summary = json['summary'] as Map<String, dynamic>;
    final rps = (summary['requestsPerSec'] as num).toDouble();
    final throughput = (summary['sizePerSec'] as num?)?.toDouble() ?? 0.0;
    final latencies = json['latencyPercentiles'] as Map<String, dynamic>;
    final p50 = (latencies['p50'] as num?)?.toDouble();
    final p95 = (latencies['p95'] as num?)?.toDouble();
    final p99 = (latencies['p99'] as num?)?.toDouble();
    final averageLatency = (summary['average'] as num).toDouble();
    if (p50 == null || p95 == null || p99 == null) {
      throw StateError('Unable to parse oha output.');
    }

    var errors = 0;
    final expectedCode = '$expectedStatus';
    final scDistribution =
        (json['statusCodeDistribution'] as Map<String, dynamic>?) ?? const {};
    for (final entry in scDistribution.entries) {
      if (entry.key == expectedCode) continue;
      errors += (entry.value as num).toInt();
    }
    final errDistribution =
        (json['errorDistribution'] as Map<String, dynamic>?) ?? const {};
    for (final value in errDistribution.values) {
      errors += (value as num).toInt();
    }

    return OhaParsed(
      rps: rps,
      p50: p50,
      p95: p95,
      latency: averageLatency,
      stability: p95 > 0 ? p99 / p95 : 1.0,
      p99: p99,
      errors: errors,
      throughput: throughput,
    );
  }

  Map<String, dynamic> _collectEnvironment() {
    final env = collectHostEnvironment();
    return {
      'cpu': env.cpu,
      'logicalProcessors': Platform.numberOfProcessors,
      'system': env.system,
      'memory': env.memory,
    };
  }
}

bool _jsonDeepEquals(Object? a, Object? b) {
  if (a == b) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !_jsonDeepEquals(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_jsonDeepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return false;
}

class _OhaRunResult {
  final String stdout;
  final String stderr;
  final int exitCode;

  _OhaRunResult(this.stdout, this.stderr, this.exitCode);
}

class OhaParsed {
  final double rps;
  final double p50;
  final double p95;
  final double p99;
  final double latency;
  final double stability;
  final int errors;
  final double throughput;

  OhaParsed({
    required this.rps,
    required this.p50,
    required this.p95,
    required this.p99,
    required this.latency,
    required this.stability,
    required this.errors,
    required this.throughput,
  });
}
