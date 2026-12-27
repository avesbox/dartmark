import 'dart:io';

import 'package:dartmark/src/package.dart';
import 'package:yaml/yaml.dart';

class HttpBuildConfig {
  final String command;
  final List<String> args;

  HttpBuildConfig({required this.command, required this.args});

  factory HttpBuildConfig.fromYaml(YamlMap map) {
    return HttpBuildConfig(
      command: map['command'] as String,
      args: (map['args'] as YamlList?)?.cast<String>().toList() ?? const [],
    );
  }
}

class HttpRunConfig {
  final String command;
  final List<String> args;
  final Map<String, String> env;

  HttpRunConfig({
    required this.command,
    this.args = const [],
    this.env = const {},
  });

  factory HttpRunConfig.fromYaml(YamlMap map) {
    return HttpRunConfig(
      command: map['command'] as String,
      args: (map['args'] as YamlList?)?.cast<String>().toList() ?? const [],
      env: (map['env'] as YamlMap?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ) ??
          const {},
    );
  }
}

class HttpWaitForReadyConfig {
  final String path;
  final int timeoutSeconds;
  final int intervalMillis;

  HttpWaitForReadyConfig({
    required this.path,
    required this.timeoutSeconds,
    required this.intervalMillis,
  });

  factory HttpWaitForReadyConfig.fromYaml(YamlMap map) {
    return HttpWaitForReadyConfig(
      path: map['path'] as String? ?? '/health',
      timeoutSeconds: (map['timeoutSeconds'] as num?)?.toInt() ?? 10,
      intervalMillis: (map['intervalMillis'] as num?)?.toInt() ?? 200,
    );
  }
}

class HttpConfig {
  final String baseUrl;
  final String endpoint;
  final String method;
  final HttpWaitForReadyConfig waitForReady;

  HttpConfig({
    required this.baseUrl,
    required this.endpoint,
    this.method = 'GET',
    required this.waitForReady,
  });

  HttpConfig copyWith({
    String? baseUrl,
    String? endpoint,
    String? method,
    HttpWaitForReadyConfig? waitForReady,
  }) {
    return HttpConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      endpoint: endpoint ?? this.endpoint,
      method: method ?? this.method,
      waitForReady: waitForReady ?? this.waitForReady,
    );
  }

  factory HttpConfig.fromYaml(YamlMap map) {
    return HttpConfig(
      baseUrl: map['baseUrl'] as String,
      endpoint: map['endpoint'] as String? ?? '/plaintext',
      method: (map['method'] as String? ?? 'GET').toUpperCase(),
      waitForReady: HttpWaitForReadyConfig.fromYaml(
        (map['waitForReady'] as YamlMap?) ?? YamlMap(),
      ),
    );
  }
}

class HttpLoadConfig {
  final int warmupSeconds;
  final int durationSeconds;
  final int concurrency;
  final List<int> concurrencyLevels;
  final int? requests;
  final int timeoutSeconds;
  final List<String> headers;
  final String? body;
  final String? bodyFile;
  final String? urlsFile;
  final bool disableKeepAlive;
  final int? rateLimitQps;
  final bool latencyCorrection;

  HttpLoadConfig({
    required this.warmupSeconds,
    required this.durationSeconds,
    required this.concurrency,
    required this.concurrencyLevels,
    required this.requests,
    required this.timeoutSeconds,
    required this.headers,
    required this.body,
    this.bodyFile,
    this.urlsFile,
    this.disableKeepAlive = false,
    this.rateLimitQps,
    this.latencyCorrection = false,
  });

  HttpLoadConfig copyWith({
    int? warmupSeconds,
    int? durationSeconds,
    int? concurrency,
    List<int>? concurrencyLevels,
    int? requests,
    int? timeoutSeconds,
    List<String>? headers,
    String? body,
    bool clearBody = false,
    String? bodyFile,
    bool clearBodyFile = false,
    String? urlsFile,
    bool clearUrlsFile = false,
    bool? disableKeepAlive,
    int? rateLimitQps,
    bool? latencyCorrection,
  }) {
    return HttpLoadConfig(
      warmupSeconds: warmupSeconds ?? this.warmupSeconds,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      concurrency: concurrency ?? this.concurrency,
      concurrencyLevels: concurrencyLevels ?? this.concurrencyLevels,
      requests: requests ?? this.requests,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      headers: headers ?? this.headers,
      body: clearBody ? null : (body ?? this.body),
      bodyFile: clearBodyFile ? null : (bodyFile ?? this.bodyFile),
      urlsFile: clearUrlsFile ? null : (urlsFile ?? this.urlsFile),
      disableKeepAlive: disableKeepAlive ?? this.disableKeepAlive,
      rateLimitQps: rateLimitQps ?? this.rateLimitQps,
      latencyCorrection: latencyCorrection ?? this.latencyCorrection,
    );
  }

  factory HttpLoadConfig.fromYaml(YamlMap map) {
    final concurrency = (map['concurrency'] as num?)?.toInt() ?? 32;
    final configuredLevels = (map['concurrencyLevels'] as YamlList?)
            ?.cast<num>()
            .map((value) => value.toInt())
            .where((value) => value > 0)
            .toList() ??
        <int>[];
    final concurrencyLevels = configuredLevels.isNotEmpty
        ? (configuredLevels.toSet().toList()..sort())
        : ({concurrency, 32, 128}.where((value) => value > 0).toList()..sort());

    return HttpLoadConfig(
      warmupSeconds: (map['warmupSeconds'] as num?)?.toInt() ?? 2,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 10,
      concurrency: concurrency,
      concurrencyLevels: concurrencyLevels,
      requests: (map['requests'] as num?)?.toInt(),
      timeoutSeconds: (map['timeoutSeconds'] as num?)?.toInt() ?? 5,
      headers:
          (map['headers'] as YamlList?)?.cast<String>().toList() ?? const [],
      body: map['body'] as String?,
      bodyFile: map['bodyFile'] as String?,
      urlsFile: map['urlsFile'] as String?,
      disableKeepAlive: map['disableKeepAlive'] as bool? ?? false,
      rateLimitQps: (map['rateLimitQps'] as num?)?.toInt(),
      latencyCorrection: map['latencyCorrection'] as bool? ?? false,
    );
  }
}

class HttpScenarioConfig {
  final String id;
  final String name;
  final String description;
  final String method;
  final String endpoint;
  final List<String> headers;
  final String? body;
  final String? bodyFile;
  final String? urlsFile;
  final bool disableKeepAlive;
  final int? rateLimitQps;
  final bool latencyCorrection;
  final int expectedStatus;
  final String? expectedBody;
  final Map<String, Object?>? expectedJson;
  final Map<String, Object?>? expectedJsonFields;
  final Map<String, String> expectedHeaders;
  final int? minBodyBytes;
  final int? warmupSeconds;
  final int? durationSeconds;
  final List<int>? concurrencyLevels;
  final int? timeoutSeconds;

  HttpScenarioConfig({
    required this.id,
    required this.name,
    required this.description,
    required this.method,
    required this.endpoint,
    this.headers = const [],
    this.body,
    this.bodyFile,
    this.urlsFile,
    this.disableKeepAlive = false,
    this.rateLimitQps,
    this.latencyCorrection = false,
    this.expectedStatus = 200,
    this.expectedBody,
    this.expectedJson,
    this.expectedJsonFields,
    this.expectedHeaders = const {},
    this.minBodyBytes,
    this.warmupSeconds,
    this.durationSeconds,
    this.concurrencyLevels,
    this.timeoutSeconds,
  });

  Map<String, Object?> toMetadataMap() => {
        'id': id,
        'name': name,
        'description': description,
        'method': method,
        'endpoint': endpoint,
        'expectedStatus': expectedStatus,
        'disableKeepAlive': disableKeepAlive,
        if (rateLimitQps != null) 'rateLimitQps': rateLimitQps,
      };

  factory HttpScenarioConfig.fromYaml(YamlMap map, {YamlMap? defaults}) {
    final defaultLevels = (defaults?['concurrencyLevels'] as YamlList?)
        ?.cast<num>()
        .map((v) => v.toInt())
        .where((v) => v > 0)
        .toList();
    final scenarioLevels = (map['concurrencyLevels'] as YamlList?)
        ?.cast<num>()
        .map((v) => v.toInt())
        .where((v) => v > 0)
        .toList();

    return HttpScenarioConfig(
      id: map['id'] as String,
      name: map['name'] as String? ?? map['id'] as String,
      description: map['description'] as String? ?? '',
      method: (map['method'] as String? ?? 'GET').toUpperCase(),
      endpoint: map['endpoint'] as String,
      headers:
          (map['headers'] as YamlList?)?.cast<String>().toList() ?? const [],
      body: map['body'] as String?,
      bodyFile: map['bodyFile'] as String?,
      urlsFile: map['urlsFile'] as String?,
      disableKeepAlive: map['disableKeepAlive'] as bool? ?? false,
      rateLimitQps: (map['rateLimitQps'] as num?)?.toInt(),
      latencyCorrection: map['latencyCorrection'] as bool? ?? false,
      expectedStatus: (map['expectedStatus'] as num?)?.toInt() ?? 200,
      expectedBody: map['expectedBody'] as String?,
      expectedJson: _yamlToMap(map['expectedJson']),
      expectedJsonFields: _yamlToMap(map['expectedJsonFields']),
      expectedHeaders: (map['expectedHeaders'] as YamlMap?)?.map(
            (k, v) => MapEntry(k.toString().toLowerCase(), v.toString()),
          ) ??
          const {},
      minBodyBytes: (map['minBodyBytes'] as num?)?.toInt(),
      warmupSeconds: (map['warmupSeconds'] as num?)?.toInt() ??
          (defaults?['warmupSeconds'] as num?)?.toInt(),
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ??
          (defaults?['durationSeconds'] as num?)?.toInt(),
      concurrencyLevels: scenarioLevels ?? defaultLevels,
      timeoutSeconds: (map['timeoutSeconds'] as num?)?.toInt() ??
          (defaults?['timeoutSeconds'] as num?)?.toInt(),
    );
  }
}

class HttpScenariosFile {
  final List<HttpScenarioConfig> scenarios;

  HttpScenariosFile({required this.scenarios});

  factory HttpScenariosFile.fromYaml(File file) {
    final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
    final defaults = yaml['defaults'] as YamlMap?;
    final rawScenarios = yaml['scenarios'] as YamlList? ?? YamlList();
    return HttpScenariosFile(
      scenarios: rawScenarios
          .cast<YamlMap>()
          .map((s) => HttpScenarioConfig.fromYaml(s, defaults: defaults))
          .toList(),
    );
  }
}

class OhaConfig {
  final String binaryPath;
  final List<String> extraArgs;

  OhaConfig({required this.binaryPath, required this.extraArgs});

  factory OhaConfig.fromYaml(YamlMap map) {
    return OhaConfig(
      binaryPath: map['binaryPath'] as String? ?? '/usr/local/bin/oha',
      extraArgs:
          (map['extraArgs'] as YamlList?)?.cast<String>().toList() ?? const [],
    );
  }
}

class HttpBenchmarkConfig {
  final PackageMetadata metadata;
  final String projectPath;
  final bool isBaseline;
  final HttpBuildConfig build;
  final HttpRunConfig run;
  final HttpConfig http;
  final HttpLoadConfig load;
  final OhaConfig oha;

  HttpBenchmarkConfig({
    required this.metadata,
    required this.projectPath,
    this.isBaseline = false,
    required this.build,
    required this.run,
    required this.http,
    required this.load,
    required this.oha,
  });

  String get framework => metadata.name;
  String? get version => metadata.version;

  HttpBenchmarkConfig copyWith({
    PackageMetadata? metadata,
    String? projectPath,
    bool? isBaseline,
    HttpBuildConfig? build,
    HttpRunConfig? run,
    HttpConfig? http,
    HttpLoadConfig? load,
    OhaConfig? oha,
  }) {
    return HttpBenchmarkConfig(
      metadata: metadata ?? this.metadata,
      projectPath: projectPath ?? this.projectPath,
      isBaseline: isBaseline ?? this.isBaseline,
      build: build ?? this.build,
      run: run ?? this.run,
      http: http ?? this.http,
      load: load ?? this.load,
      oha: oha ?? this.oha,
    );
  }

  /// Applies a shared [HttpScenarioConfig] onto this framework config.
  HttpBenchmarkConfig withScenario(HttpScenarioConfig scenario) {
    final levels = scenario.concurrencyLevels ?? load.concurrencyLevels;
    return copyWith(
      http: http.copyWith(
        endpoint: scenario.endpoint,
        method: scenario.method,
      ),
      load: load.copyWith(
        warmupSeconds: scenario.warmupSeconds ?? load.warmupSeconds,
        durationSeconds: scenario.durationSeconds ?? load.durationSeconds,
        concurrency: levels.first,
        concurrencyLevels: levels,
        timeoutSeconds: scenario.timeoutSeconds ?? load.timeoutSeconds,
        headers: scenario.headers,
        body: scenario.body,
        clearBody: scenario.body == null,
        bodyFile: scenario.bodyFile,
        clearBodyFile: scenario.bodyFile == null,
        urlsFile: scenario.urlsFile,
        clearUrlsFile: scenario.urlsFile == null,
        disableKeepAlive: scenario.disableKeepAlive,
        rateLimitQps: scenario.rateLimitQps,
        latencyCorrection: scenario.latencyCorrection,
      ),
    );
  }

  factory HttpBenchmarkConfig.fromYaml(File file) {
    final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
    return HttpBenchmarkConfig(
      metadata: PackageMetadata.fromYaml(yaml, nameKey: 'framework'),
      projectPath: yaml['projectPath'] as String,
      isBaseline: yaml['baseline'] as bool? ?? false,
      build: HttpBuildConfig.fromYaml(yaml['build'] as YamlMap),
      run: HttpRunConfig.fromYaml(yaml['run'] as YamlMap),
      http: HttpConfig.fromYaml(yaml['http'] as YamlMap),
      load: HttpLoadConfig.fromYaml(
        (yaml['load'] as YamlMap?) ?? YamlMap(),
      ),
      oha: OhaConfig.fromYaml((yaml['oha'] as YamlMap?) ?? YamlMap()),
    );
  }
}

Map<String, Object?>? _yamlToMap(Object? value) {
  if (value == null) return null;
  if (value is YamlMap) {
    return value.map((k, v) => MapEntry(k.toString(), _yamlToPlain(v)));
  }
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), _yamlToPlain(v)));
  }
  return null;
}

Object? _yamlToPlain(Object? value) {
  if (value is YamlMap) {
    return value.map((k, v) => MapEntry(k.toString(), _yamlToPlain(v)));
  }
  if (value is YamlList) {
    return value.map(_yamlToPlain).toList();
  }
  return value;
}
