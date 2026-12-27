import 'dart:io';

import 'package:dartmark/src/executor.dart';

Future<void> main(List<String> arguments) async {
  final flags = arguments.where((a) => a.startsWith('--')).toList();
  final hasTrackFlag = flags.any(
    (a) =>
        a == '--http' ||
        a == '--validation' ||
        a == '--orm' ||
        a == '--reactivity',
  );
  final runAll = !hasTrackFlag;
  final frameworkFilter = _parseCsvOption(arguments, '--framework=');
  final packageFilter = _parseCsvOption(arguments, '--package=');
  final scenarioFilter = _parseCsvOption(arguments, '--scenario=');
  final quickHttp = arguments.contains('--quick');

  final httpConfigs = (runAll || arguments.contains('--http'))
      ? _discoverHttpConfigs(frameworkFilter: frameworkFilter)
      : const <String>[];
  final validationConfigs = (runAll || arguments.contains('--validation'))
      ? _discoverValidationConfigs()
      : const <String>[];
  final ormConfigs = (runAll || arguments.contains('--orm'))
      ? _discoverOrmConfigs()
      : const <String>[];
  final reactivityConfigs = (runAll || arguments.contains('--reactivity'))
      ? _discoverReactivityConfigs(
          packageFilter:
              packageFilter.isNotEmpty ? packageFilter : frameworkFilter,
        )
      : const <String>[];
  final Executor executor = Executor(
    validationConfigs: validationConfigs,
    httpConfigs: httpConfigs,
    ormConfigs: ormConfigs,
    reactivityConfigs: reactivityConfigs,
    scenarioFilter: scenarioFilter,
    quickHttp: quickHttp,
  );
  await executor.execute();

  exit(0);
}

Set<String> _parseCsvOption(List<String> arguments, String prefix) {
  final values = <String>{};
  for (final arg in arguments) {
    if (arg.startsWith(prefix)) {
      values.addAll(
        arg
            .substring(prefix.length)
            .split(',')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty),
      );
    }
  }
  return values;
}

List<String> _discoverHttpConfigs({Set<String> frameworkFilter = const {}}) {
  final configsDir = Directory('configs/http');
  if (!configsDir.existsSync()) {
    return const [];
  }
  final files = configsDir.listSync();
  final configs = <String>[];
  if (files.isEmpty) {
    print('No HTTP benchmark configurations found in ${configsDir.path}.');
    return const [];
  }
  for (final file in files) {
    if (file is File && file.path.toLowerCase().endsWith('.yaml')) {
      final fileName =
          file.uri.pathSegments.last.toLowerCase();
      if (fileName == 'scenarios.yaml') continue;
      final stem = fileName.substring(0, fileName.length - 5);
      if (frameworkFilter.isNotEmpty && !frameworkFilter.contains(stem)) {
        continue;
      }
      configs.add(file.path);
    }
  }
  configs.sort();
  print(
    'Discovered ${configs.length} HTTP benchmark configuration(s) in ${configsDir.path}.',
  );
  return configs;
}

List<String> _discoverValidationConfigs() {
  final configsDir = Directory('configs/validation');
  if (!configsDir.existsSync()) {
    return const [];
  }
  final files = configsDir.listSync();
  final configs = <String>[];
  if (files.isEmpty) {
    print('No validation benchmark configurations found in ${configsDir.path}.');
    return const [];
  }
  for (final file in files) {
    if (file is File && file.path.toLowerCase().endsWith('.yaml')) {
      configs.add(file.path);
    }
  }
  print(
    'Discovered ${configs.length} validation benchmark configuration(s) in ${configsDir.path}.',
  );
  return configs;
}

List<String> _discoverOrmConfigs() {
  final configsDir = Directory('configs/orm');
  if (!configsDir.existsSync()) {
    return const [];
  }
  final files = configsDir.listSync();
  final configs = <String>[];
  if (files.isEmpty) {
    print('No ORM benchmark configurations found in ${configsDir.path}.');
    return const [];
  }
  for (final file in files) {
    if (file is File && file.path.toLowerCase().endsWith('.yaml')) {
      configs.add(file.path);
    }
  }
  print(
    'Discovered ${configs.length} ORM benchmark configuration(s) in ${configsDir.path}.',
  );
  return configs;
}

List<String> _discoverReactivityConfigs({Set<String> packageFilter = const {}}) {
  final configsDir = Directory('configs/reactivity');
  if (!configsDir.existsSync()) {
    return const [];
  }
  final files = configsDir.listSync();
  final configs = <String>[];
  if (files.isEmpty) {
    print('No reactivity benchmark configurations found in ${configsDir.path}.');
    return const [];
  }
  for (final file in files) {
    if (file is File && file.path.toLowerCase().endsWith('.yaml')) {
      final fileName = file.uri.pathSegments.last.toLowerCase();
      final stem = fileName.substring(0, fileName.length - 5);
      if (packageFilter.isNotEmpty && !packageFilter.contains(stem)) {
        continue;
      }
      configs.add(file.path);
    }
  }
  configs.sort();
  print(
    'Discovered ${configs.length} reactivity benchmark configuration(s) in ${configsDir.path}.',
  );
  return configs;
}
