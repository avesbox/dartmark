import 'dart:io';

import 'package:dartmark/src/package.dart';
import 'package:yaml/yaml.dart';

class OrmBuildConfig {
  final String command;
  final List<String> args;

  OrmBuildConfig({required this.command, required this.args});

  factory OrmBuildConfig.fromYaml(YamlMap map) {
    return OrmBuildConfig(
      command: map['command'] as String,
      args: (map['args'] as YamlList?)?.cast<String>().toList() ?? const [],
    );
  }
}

class OrmRunConfig {
  final String command;
  final List<String> args;
  final Map<String, String> env;

  OrmRunConfig({
    required this.command,
    this.args = const [],
    this.env = const {},
  });

  factory OrmRunConfig.fromYaml(YamlMap map) {
    return OrmRunConfig(
      command: map['command'] as String,
      args: (map['args'] as YamlList?)?.cast<String>().toList() ?? const [],
      env: (map['env'] as YamlMap?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ) ??
          const {},
    );
  }
}

class OrmBenchmarkConfig {
  final PackageMetadata metadata;
  final String projectPath;
  final OrmBuildConfig build;
  final OrmRunConfig run;

  OrmBenchmarkConfig({
    required this.metadata,
    required this.projectPath,
    required this.build,
    required this.run,
  });

  String get framework => metadata.name;
  String? get version => metadata.version;

  factory OrmBenchmarkConfig.fromYaml(File file) {
    final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
    return OrmBenchmarkConfig(
      metadata: PackageMetadata.fromYaml(yaml, nameKey: 'framework'),
      projectPath: yaml['projectPath'] as String,
      build: OrmBuildConfig.fromYaml(yaml['build'] as YamlMap),
      run: OrmRunConfig.fromYaml(yaml['run'] as YamlMap),
    );
  }
}
