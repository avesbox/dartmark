import 'package:dartmark/src/acanthis.dart';
import 'package:dartmark/src/ack.dart';
import 'package:dartmark/src/ez_validator.dart';
import 'package:dartmark/src/json_schema_builder.dart';
import 'package:dartmark/src/luthor.dart';
import 'package:dartmark/src/objects.dart';
import 'package:dartmark/src/package.dart';
import 'package:dartmark/src/vine.dart';
import 'package:dartmark/src/zard.dart';
import 'package:test/test.dart';

void main() {
  final benchmarks = <Package>[
    AcanthisBench(),
    AckBench(),
    EzValidatorBench(),
    JsonSchemaBuilderBench(),
    LuthorBench(),
    VineBench(),
    ZardBench(),
  ];

  final missingRequired = Map<String, dynamic>.of(flatObject)..remove('string');

  for (final bench in benchmarks) {
    group(bench.name, () {
      test('passes preflight verification for all valid and invalid fixtures',
          () {
        bench.verify();
      });

      test('rejects missing required fields', () {
        expect(bench.rejectsInvalid('flat_object', missingRequired), isTrue);
      });
    });
  }
}
