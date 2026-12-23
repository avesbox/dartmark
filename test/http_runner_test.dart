import 'dart:io';

import 'package:dartmark/src/http_config.dart';
import 'package:dartmark/src/orm_config.dart';
import 'package:dartmark/src/package.dart';
import 'package:dartmark/src/validation_config.dart';
import 'package:test/test.dart';

void main() {
  group('ProcessMemoryMonitor', () {
    test('parses VmRSS and VmHWM from Linux /proc/<pid>/status', () {
      const sample = '''
Name:\tserver.exe
State:\tS (sleeping)
VmPeak:\t   98432 kB
VmSize:\t   98432 kB
VmHWM:\t   31200 kB
VmRSS:\t   24576 kB
RssAnon:\t   18000 kB
''';
      final parsed = ProcessMemoryMonitor.parseLinuxProcStatus(sample);
      expect(parsed.rssBytes, 24576 * 1024);
      expect(parsed.hwmBytes, 31200 * 1024);
    });

    test('aggregates sampled RSS with kernel peak high-water mark', () {
      final summary = ProcessMemoryMonitor.aggregateSamples(
        [20 * 1024 * 1024, 24 * 1024 * 1024, 22 * 1024 * 1024],
        28 * 1024 * 1024,
      );
      expect(summary.avgBytes, 22 * 1024 * 1024);
      expect(summary.peakBytes, 28 * 1024 * 1024);
    });

    test('falls back to max sampled RSS when VmHWM is unavailable', () {
      final summary = ProcessMemoryMonitor.aggregateSamples(
        [18 * 1024 * 1024, 26 * 1024 * 1024],
        0,
      );
      expect(summary.avgBytes, 22 * 1024 * 1024);
      expect(summary.peakBytes, 26 * 1024 * 1024);
    });
  });

  group('Unified config metadata', () {
    test('parses validation, http, and orm configs through PackageMetadata',
        () {
      final validation =
          ValidationConfig.fromYaml(File('configs/validation/acanthis.yaml'));
      final http =
          HttpBenchmarkConfig.fromYaml(File('configs/http/serinus.yaml'));
      final orm = OrmBenchmarkConfig.fromYaml(File('configs/orm/loxia.yaml'));

      expect(validation.name, 'acanthis');
      expect(validation.metadata.homepage, 'https://acanthis.dev');
      expect(http.framework, 'serinus');
      expect(http.metadata.features, isNotEmpty);
      expect(orm.framework, 'loxia');
      expect(orm.metadata.toMap(nameField: 'framework')['framework'], 'loxia');
    });

    test('parses every HTTP benchmark config', () {
      final configs = Directory('configs/http')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.yaml'))
          .map(HttpBenchmarkConfig.fromYaml)
          .toList();
      final byName = {for (final c in configs) c.framework: c};

      expect(byName.keys, containsAll(['dox', 'vania', 'serinus']));
      expect(byName['serinus']!.version, '3.0.0-dev.1');
      for (final config in configs) {
        expect(Directory(config.projectPath).existsSync(), isTrue,
            reason: 'Missing projectPath for ${config.framework}');
      }
    });
  });
}
