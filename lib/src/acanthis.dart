import 'package:acanthis/acanthis.dart';
import 'package:dartmark/src/package.dart';

final flatObjectSchema = object({
  'number': integer(),
  'negNumber': integer(),
  'infiniteNumber': doubleType(),
  'string': string(),
  'longString': string(),
  'boolean': boolean(),
});

final nestedObjectSchema = object({
  'number': integer(),
  'negNumber': integer(),
  'infiniteNumber': doubleType(),
  'string': string(),
  'longString': string(),
  'boolean': boolean(),
  'deeplyNested': object({
    'foo': string(),
    'num': integer(),
    'bool': boolean(),
  }),
});

final deeplyNestedObjectSchema = object({
  'number': integer(),
  'negNumber': integer(),
  'infiniteNumber': doubleType(),
  'string': string(),
  'longString': string(),
  'boolean': boolean(),
  'deeplyNested': object({
    'foo': string(),
    'num': integer(),
    'bool': boolean(),
    'deeplyNested2': object({
      'foo2': string(),
      'num2': integer(),
      'bool2': boolean(),
    }),
  }),
});

final flatArraySchema = flatObjectSchema.list();

final nestedArraySchema = object({
  'number': integer(),
  'negNumber': integer(),
  'infiniteNumber': doubleType(),
  'string': string(),
  'longString': string(),
  'boolean': boolean(),
  'deeplyNested': object({
    'foo': string(),
    'num': integer(),
    'bool': boolean(),
  }).list(),
}).list();

final deeplyNestedArraySchema = object({
  'number': integer(),
  'negNumber': integer(),
  'infiniteNumber': doubleType(),
  'string': string(),
  'longString': string(),
  'boolean': boolean(),
  'deeplyNested': object({
    'foo': string(),
    'num': integer(),
    'bool': boolean(),
    'deeplyNested2': object({
      'foo2': string(),
      'num2': integer(),
      'bool2': boolean(),
    }).list(),
  }).list(),
}).list();

class AcanthisBench extends Package {
  @override
  String get name => 'acanthis';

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
  await AcanthisBench().run();
}
