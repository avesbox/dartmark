import 'package:dartmark/src/package.dart';
import 'package:zard/zard.dart';

final flatObjectSchema = z.map({
  'number': z.int(),
  'negNumber': z.int(),
  'infiniteNumber': z.double(),
  'string': z.string(),
  'longString': z.string(),
  'boolean': z.bool(),
});

final nestedObjectSchema = z.map({
  'number': z.int(),
  'negNumber': z.int(),
  'infiniteNumber': z.double(),
  'string': z.string(),
  'longString': z.string(),
  'boolean': z.bool(),
  'deeplyNested': z.map({
    'foo': z.string(),
    'num': z.int(),
    'bool': z.bool(),
  }),
});

final deeplyNestedObjectSchema = z.map({
  'number': z.int(),
  'negNumber': z.int(),
  'infiniteNumber': z.double(),
  'string': z.string(),
  'longString': z.string(),
  'boolean': z.bool(),
  'deeplyNested': z.map({
    'foo': z.string(),
    'num': z.int(),
    'bool': z.bool(),
    'deeplyNested2': z.map({
      'foo2': z.string(),
      'num2': z.int(),
      'bool2': z.bool(),
    }),
  }),
});

final flatArraySchema = z.list(flatObjectSchema);

final nestedArraySchema = z.list(
  z.map({
    'number': z.int(),
    'negNumber': z.int(),
    'infiniteNumber': z.double(),
    'string': z.string(),
    'longString': z.string(),
    'boolean': z.bool(),
    'deeplyNested': z.list(
      z.map({
        'foo': z.string(),
        'num': z.int(),
        'bool': z.bool(),
      }),
    ),
  }),
);

final deeplyNestedArraySchema = z.list(
  z.map({
    'number': z.int(),
    'negNumber': z.int(),
    'infiniteNumber': z.double(),
    'string': z.string(),
    'longString': z.string(),
    'boolean': z.bool(),
    'deeplyNested': z.list(
      z.map({
        'foo': z.string(),
        'num': z.int(),
        'bool': z.bool(),
        'deeplyNested2': z.list(
          z.map({
            'foo2': z.string(),
            'num2': z.int(),
            'bool2': z.bool(),
          }),
        ),
      }),
    ),
  }),
);

class ZardBench extends Package {
  @override
  String get name => 'zard';

  @override
  Object? parseFlatObject(Map<String, dynamic> json) =>
      flatObjectSchema.parse(json);

  @override
  Object? parseNestedObject(Map<String, dynamic> json) =>
      nestedObjectSchema.parse(json);

  @override
  Object? parseDeeplyNestedObject(Map<String, dynamic> json) =>
      deeplyNestedObjectSchema.parse(json);

  @override
  Object? parseFlatArray(List<Map<String, dynamic>> json) =>
      flatArraySchema.parse(json);

  @override
  Object? parseNestedArray(List<Map<String, dynamic>> json) =>
      nestedArraySchema.parse(json);

  @override
  Object? parseDeeplyNestedArray(List<Map<String, dynamic>> json) =>
      deeplyNestedArraySchema.parse(json);
}

Future<void> main() async {
  await ZardBench().run();
}
