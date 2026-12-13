import 'dart:io';

import 'package:dartmark/src/package.dart';
import 'package:yaml/yaml.dart';

class ValidationConfig {
  final PackageMetadata metadata;

  const ValidationConfig({required this.metadata});

  String get name => metadata.name;

  factory ValidationConfig.fromYaml(File file) {
    final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
    return ValidationConfig(
      metadata: PackageMetadata.fromYaml(yaml, nameKey: 'name'),
    );
  }
}
