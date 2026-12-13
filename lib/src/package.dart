import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartmark/src/objects.dart';
import 'package:yaml/yaml.dart';

/// Current Dartmark benchmark standard version shared by validation, HTTP,
/// and ORM tracks (AOT build -> preflight verify -> warmup -> measured run).
const String kBenchmarkStandardVersion = '2.0';

// Escaping sink prevents AOT dead-code elimination of benchmarked calls.
Object? _benchmarkSink;

/// Shared package metadata parsed from every `configs/<track>/*.yaml`.
class PackageMetadata {
  final String name;
  final String? version;
  final String description;
  final String publisher;
  final String publisherUrl;
  final String repository;
  final String homepage;
  final List<ConfigFeature> features;

  const PackageMetadata({
    required this.name,
    this.version,
    this.description = '',
    this.publisher = '',
    this.publisherUrl = '',
    this.repository = '',
    this.homepage = '',
    this.features = const [],
  });

  factory PackageMetadata.fromYaml(YamlMap yaml, {String? nameKey}) {
    final resolvedName =
        (nameKey != null ? yaml[nameKey] : yaml['name'] ?? yaml['framework'])
            as String;
    return PackageMetadata(
      name: resolvedName,
      version: yaml['version']?.toString(),
      description: yaml['description'] as String? ?? '',
      publisher: yaml['publisher'] as String? ?? '',
      publisherUrl: yaml['publisherUrl'] as String? ?? '',
      repository: yaml['repository'] as String? ?? '',
      homepage: yaml['homepage'] as String? ?? '',
      features: (yaml['features'] as YamlList? ?? const [])
          .map(
            (f) => ConfigFeature(
              title: f['title'] as String,
              description: f['description'] as String,
            ),
          )
          .toList(),
    );
  }

  Map<String, Object?> toMap({
    String nameField = 'name',
    String? resolvedVersion,
  }) =>
      {
        nameField: name,
        'version': resolvedVersion ?? version ?? 'unknown',
        'description': description,
        'publisher': publisher,
        'publisherUrl': publisherUrl,
        'repository': repository,
        'homepage': homepage,
        'features': [
          for (final f in features)
            {
              'title': f.title,
              'description': f.description,
            },
        ],
      };
}

class ConfigFeature {
  final String title;
  final String description;

  const ConfigFeature({
    required this.title,
    required this.description,
  });
}

/// Shared active-load process memory monitor used by out-of-process benchmark
/// runners (HTTP servers and ORM binaries) so memory is measured identically.
class ProcessMemoryMonitor {
  final int pid;
  final Duration interval;
  final List<int> _rssSamples = [];
  int _peakHwmBytes = 0;
  bool _sampling = false;
  Timer? _timer;

  ProcessMemoryMonitor(
    this.pid, {
    this.interval = const Duration(milliseconds: 250),
  });

  Future<void> sampleNow() async {
    if (_sampling) return;
    _sampling = true;
    try {
      final reading = await readProcessMemory(pid);
      if (reading.rssBytes > 0) _rssSamples.add(reading.rssBytes);
      if (reading.hwmBytes > _peakHwmBytes) _peakHwmBytes = reading.hwmBytes;
    } finally {
      _sampling = false;
    }
  }

  Future<void> start() async {
    await sampleNow();
    _timer = Timer.periodic(interval, (_) => sampleNow());
  }

  Future<({int peakBytes, int avgBytes})> stop() async {
    _timer?.cancel();
    _timer = null;
    await sampleNow();
    return aggregateSamples(_rssSamples, _peakHwmBytes);
  }

  static Future<({int rssBytes, int hwmBytes})> readProcessMemory(
    int pid,
  ) async {
    if (Platform.isWindows) {
      final result = await Process.run(
        'tasklist',
        ['/FI', 'PID eq $pid', '/FO', 'CSV', '/NH'],
      );
      if (result.exitCode == 0) {
        final line = (result.stdout as String).trim();
        final parts = line.split(',');
        if (parts.length >= 5) {
          final memStr = parts[4]
              .replaceAll('"', '')
              .replaceAll(' K', '')
              .replaceAll(',', '')
              .trim();
          final kb = int.tryParse(memStr);
          if (kb != null) {
            final bytes = kb * 1024;
            return (rssBytes: bytes, hwmBytes: bytes);
          }
        }
      }
      return (rssBytes: 0, hwmBytes: 0);
    }

    // Linux / Docker: /proc/<pid>/status reports VmRSS and VmHWM in kB,
    // independent of kernel page size (4KB vs 16KB/64KB on arm64).
    final statusFile = File('/proc/$pid/status');
    if (statusFile.existsSync()) {
      try {
        final parsed = parseLinuxProcStatus(await statusFile.readAsString());
        if (parsed.rssBytes > 0 || parsed.hwmBytes > 0) {
          return parsed;
        }
      } catch (_) {}
    }

    final statmFile = File('/proc/$pid/statm');
    if (statmFile.existsSync()) {
      try {
        final contents = await statmFile.readAsString();
        final parts = contents.trim().split(' ');
        if (parts.length >= 2) {
          final residentPages = int.tryParse(parts[1]);
          if (residentPages != null) {
            final bytes = residentPages * 4096;
            return (rssBytes: bytes, hwmBytes: bytes);
          }
        }
      } catch (_) {}
    }

    try {
      final result = await Process.run('ps', ['-o', 'rss=', '-p', '$pid']);
      if (result.exitCode == 0) {
        final rssKb = int.tryParse((result.stdout as String).trim());
        if (rssKb != null) {
          final bytes = rssKb * 1024;
          return (rssBytes: bytes, hwmBytes: bytes);
        }
      }
    } catch (_) {}
    return (rssBytes: 0, hwmBytes: 0);
  }

  /// Parses `VmRSS` (current RSS) and `VmHWM` (kernel-tracked peak RSS) from
  /// Linux `/proc/<pid>/status` content.
  static ({int rssBytes, int hwmBytes}) parseLinuxProcStatus(
    String statusContent,
  ) {
    var rssBytes = 0;
    var hwmBytes = 0;
    for (final line in statusContent.split('\n')) {
      if (line.startsWith('VmRSS:')) {
        final match = RegExp(r'(\d+)').firstMatch(line);
        if (match != null) rssBytes = int.parse(match.group(1)!) * 1024;
      } else if (line.startsWith('VmHWM:')) {
        final match = RegExp(r'(\d+)').firstMatch(line);
        if (match != null) hwmBytes = int.parse(match.group(1)!) * 1024;
      }
    }
    return (rssBytes: rssBytes, hwmBytes: hwmBytes);
  }

  static ({int peakBytes, int avgBytes}) aggregateSamples(
    List<int> rssSamples,
    int peakHwmBytes,
  ) {
    if (rssSamples.isEmpty) {
      return (peakBytes: peakHwmBytes, avgBytes: peakHwmBytes);
    }
    var sum = 0;
    var maxSample = 0;
    for (final sample in rssSamples) {
      sum += sample;
      if (sample > maxSample) maxSample = sample;
    }
    final avg = (sum / rssSamples.length).round();
    final peak = peakHwmBytes > maxSample ? peakHwmBytes : maxSample;
    return (peakBytes: peak, avgBytes: avg);
  }
}

/// Shared host environment collector for every benchmark track.
({String cpu, String memory, String system}) collectHostEnvironment() {
  var cpu = Platform.environment['PROCESSOR_IDENTIFIER'] ??
      '${Platform.numberOfProcessors} cores';
  var memory = 'unknown';

  if (Platform.isLinux) {
    final cpuinfo = File('/proc/cpuinfo');
    if (cpuinfo.existsSync()) {
      for (final line in cpuinfo.readAsLinesSync()) {
        if (line.startsWith('model name')) {
          final sep = line.indexOf(':');
          if (sep != -1) {
            cpu = line.substring(sep + 1).trim();
            break;
          }
        }
      }
    }
    final meminfo = File('/proc/meminfo');
    if (meminfo.existsSync()) {
      for (final line in meminfo.readAsLinesSync()) {
        if (line.startsWith('MemTotal:')) {
          final match = RegExp(r'(\d+)').firstMatch(line);
          if (match != null) {
            final kb = int.parse(match.group(1)!);
            memory = '${(kb / (1024 * 1024)).ceil()} GB';
            break;
          }
        }
      }
    }
  }

  return (
    cpu: cpu,
    memory: memory,
    system: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
  );
}

/// Shared synchronous validation benchmark contract:
/// preflight verify -> warmup -> seeded-randomized batched measurement.
abstract class Package {
  String get name;

  Object? parseFlatObject(Map<String, dynamic> json);

  Object? parseNestedObject(Map<String, dynamic> json);

  Object? parseDeeplyNestedObject(Map<String, dynamic> json);

  Object? parseFlatArray(List<Map<String, dynamic>> json);

  Object? parseNestedArray(List<Map<String, dynamic>> json);

  Object? parseDeeplyNestedArray(List<Map<String, dynamic>> json);

  /// Returns whether a non-throwing validation result represents valid data.
  bool isValidResult(Object? result) => true;

  /// Optional per-case warning attached to emitted benchmark results.
  String? warningForCase(String caseName) => null;

  /// Verifies that [caseName] rejects [payload].
  /// Libraries that retain failure diagnostics on compiled validators (e.g. Vine)
  /// should override this to validate against a fresh validator instance.
  bool rejectsInvalid(String caseName, Object payload) {
    try {
      final result = switch (caseName) {
        'flat_object' => parseFlatObject(payload as Map<String, dynamic>),
        'nested_object' => parseNestedObject(payload as Map<String, dynamic>),
        'deeply_nested_object' =>
          parseDeeplyNestedObject(payload as Map<String, dynamic>),
        'flat_array' => parseFlatArray(payload as List<Map<String, dynamic>>),
        'nested_array' =>
          parseNestedArray(payload as List<Map<String, dynamic>>),
        'deeply_nested_array' =>
          parseDeeplyNestedArray(payload as List<Map<String, dynamic>>),
        _ => throw ArgumentError('Unknown benchmark case: $caseName'),
      };
      return !isValidResult(result);
    } catch (_) {
      return true;
    }
  }

  List<_BenchCase> _cases() => [
        _BenchCase(
          'flat_object',
          () => parseFlatObject(flatObject),
          flatObject,
          invalidFlatObject,
        ),
        _BenchCase(
          'nested_object',
          () => parseNestedObject(nestedObject),
          nestedObject,
          invalidNestedObject,
        ),
        _BenchCase(
          'deeply_nested_object',
          () => parseDeeplyNestedObject(deeplyNestedObject),
          deeplyNestedObject,
          invalidDeeplyNestedObject,
        ),
        _BenchCase(
          'flat_array',
          () => parseFlatArray(flatArray),
          flatArray,
          invalidFlatArray,
        ),
        _BenchCase(
          'nested_array',
          () => parseNestedArray(nestedArray),
          nestedArray,
          invalidNestedArray,
        ),
        _BenchCase(
          'deeply_nested_array',
          () => parseDeeplyNestedArray(deeplyNestedArray),
          deeplyNestedArray,
          invalidDeeplyNestedArray,
        ),
      ];

  /// Preflight correctness gate: every valid fixture must pass without mutation
  /// and every invalid fixture must be rejected before any timing starts.
  void verify() {
    for (final c in _cases()) {
      final before = jsonEncode(c.validPayload);
      final result = c.run();
      if (!isValidResult(result)) {
        throw StateError('$name/${c.name}: rejected valid payload');
      }
      if (before != jsonEncode(c.validPayload)) {
        throw StateError('$name/${c.name}: mutated valid payload');
      }
      if (!rejectsInvalid(c.name, c.invalidPayload)) {
        throw StateError('$name/${c.name}: accepted invalid payload');
      }
    }
  }

  Future<void> run({
    int rounds = 5,
    int warmupMs = 150,
    int roundMs = 150,
    int seed = 42,
  }) async {
    verify();

    final cases = _cases();
    final batchSizes = <String, int>{};
    for (final c in cases) {
      batchSizes[c.name] = _calibrateAndWarmup(c.run, warmupMs);
    }

    final roundOpsPerSec = {for (final c in cases) c.name: <double>[]};
    final batchNsSamples = {for (final c in cases) c.name: <double>[]};

    final random = Random(seed);
    for (var r = 0; r < rounds; r++) {
      final order = List<_BenchCase>.of(cases)..shuffle(random);
      for (final c in order) {
        final sample = _measureRound(c.run, batchSizes[c.name]!, roundMs);
        roundOpsPerSec[c.name]!.add(sample.opsPerSec);
        batchNsSamples[c.name]!.addAll(sample.batchNs);
      }
    }

    final env = collectHostEnvironment();
    final rawScores = <String, double>{};
    for (final c in cases) {
      final ops = roundOpsPerSec[c.name]!;
      rawScores[c.name] = ops.reduce((a, b) => a + b) / ops.length;
    }

    final bestScore = rawScores.values.reduce(max);
    final worstScore = rawScores.values.reduce(min);

    for (final c in cases) {
      final ops = roundOpsPerSec[c.name]!;
      final meanOps = rawScores[c.name]!;
      final variance =
          ops.map((x) => pow(x - meanOps, 2)).reduce((a, b) => a + b) /
              ops.length;
      final stdDev = sqrt(variance);
      final stdDevPct = meanOps == 0 ? 0.0 : (stdDev / meanOps) * 100;

      final ns = batchNsSamples[c.name]!..sort();
      final avgNs = ns.reduce((a, b) => a + b) / ns.length;
      final diffFromBest =
          bestScore == 0 ? 0.0 : ((bestScore - meanOps) / bestScore) * 100;

      print(jsonEncode({
        'group': name,
        'name': c.name,
        'warningMessage': warningForCase(c.name),
        'avgScore': meanOps,
        'avgScorePerSecond': meanOps,
        'stdDevPercentage': stdDevPct,
        'stdDev': stdDev,
        'best': meanOps == bestScore,
        'differenceFromBest': diffFromBest,
        'worst': meanOps == worstScore,
        'avgTime': avgNs,
        'minTime': ns.first,
        'maxTime': ns.last,
        'p50Time': _percentile(ns, 0.50),
        'p75Time': _percentile(ns, 0.75),
        'p95Time': _percentile(ns, 0.95),
        'p99Time': _percentile(ns, 0.99),
        'p999Time': _percentile(ns, 0.999),
        'cpu': env.cpu,
        'memory': env.memory,
        'system': env.system,
      }));
    }

    if (_benchmarkSink == Object()) {
      stderr.writeln('unreachable');
    }
  }
}

class _BenchCase {
  final String name;
  final Object? Function() run;
  final Object validPayload;
  final Object invalidPayload;

  const _BenchCase(this.name, this.run, this.validPayload, this.invalidPayload);
}

int _calibrateAndWarmup(Object? Function() run, int warmupMs) {
  final warmupWatch = Stopwatch()..start();
  var batchSize = 64;
  while (true) {
    final probe = Stopwatch()..start();
    for (var i = 0; i < batchSize; i++) {
      _benchmarkSink = run();
    }
    probe.stop();
    if (probe.elapsedMicroseconds >= 1000 || batchSize >= 1 << 16) {
      break;
    }
    batchSize *= 2;
  }
  while (warmupWatch.elapsedMilliseconds < warmupMs) {
    for (var i = 0; i < batchSize; i++) {
      _benchmarkSink = run();
    }
  }
  warmupWatch.stop();
  return batchSize;
}

({double opsPerSec, List<double> batchNs}) _measureRound(
  Object? Function() run,
  int batchSize,
  int roundMs,
) {
  final batchNs = <double>[];
  final totalWatch = Stopwatch()..start();
  final batchWatch = Stopwatch();
  var totalOps = 0;
  var totalTicks = 0;

  while (totalWatch.elapsedMilliseconds < roundMs) {
    batchWatch
      ..reset()
      ..start();
    for (var i = 0; i < batchSize; i++) {
      _benchmarkSink = run();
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
  return (opsPerSec: opsPerSec, batchNs: batchNs);
}

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final index = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return sorted[index];
}
