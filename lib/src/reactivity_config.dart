import 'dart:io';

import 'package:dartmark/src/package.dart';
import 'package:yaml/yaml.dart';

class ReactivityBuildConfig {
  final String command;
  final List<String> args;

  const ReactivityBuildConfig({required this.command, required this.args});

  factory ReactivityBuildConfig.fromYaml(YamlMap map) {
    return ReactivityBuildConfig(
      command: map['command'] as String,
      args: (map['args'] as YamlList?)?.cast<String>().toList() ?? const [],
    );
  }
}

class ReactivityRunConfig {
  final String command;
  final List<String> args;

  const ReactivityRunConfig({required this.command, this.args = const []});

  factory ReactivityRunConfig.fromYaml(YamlMap map) {
    return ReactivityRunConfig(
      command: map['command'] as String,
      args: (map['args'] as YamlList?)?.cast<String>().toList() ?? const [],
    );
  }
}

class ReactivityBenchmarkConfig {
  final PackageMetadata metadata;
  final String projectPath;
  final String paradigm;
  final bool isBaseline;
  final ReactivityBuildConfig build;
  final ReactivityRunConfig run;

  const ReactivityBenchmarkConfig({
    required this.metadata,
    required this.projectPath,
    required this.paradigm,
    this.isBaseline = false,
    required this.build,
    required this.run,
  });

  String get name => metadata.name;
  String? get version => metadata.version;

  factory ReactivityBenchmarkConfig.fromYaml(File file) {
    final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
    return ReactivityBenchmarkConfig(
      metadata: PackageMetadata.fromYaml(yaml, nameKey: 'name'),
      projectPath: yaml['projectPath'] as String,
      paradigm: yaml['paradigm'] as String? ?? 'signals',
      isBaseline: yaml['baseline'] as bool? ?? false,
      build: ReactivityBuildConfig.fromYaml(yaml['build'] as YamlMap),
      run: ReactivityRunConfig.fromYaml(yaml['run'] as YamlMap),
    );
  }
}
