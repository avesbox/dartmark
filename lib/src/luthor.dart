import 'package:dartmark/src/package.dart';
import 'package:luthor/luthor.dart';

final flatObjectSchema = l.schema({
  'number': l.int().required(),
  'negNumber': l.int().required(),
  'infiniteNumber': l.double().required(),
  'string': l.string().required(),
  'longString': l.string().required(),
  'boolean': l.bool().required(),
}).required();

final nestedObjectSchema = l.schema({
  'number': l.int().required(),
  'negNumber': l.int().required(),
  'infiniteNumber': l.double().required(),
  'string': l.string().required(),
  'longString': l.string().required(),
  'boolean': l.bool().required(),
  'deeplyNested': l.schema({
    'foo': l.string().required(),
    'num': l.int().required(),
    'bool': l.bool().required(),
  }).required(),
}).required();

final deeplyNestedObjectSchema = l.schema({
  'number': l.int().required(),
  'negNumber': l.int().required(),
  'infiniteNumber': l.double().required(),
  'string': l.string().required(),
  'longString': l.string().required(),
  'boolean': l.bool().required(),
  'deeplyNested': l.schema({
    'foo': l.string().required(),
    'num': l.int().required(),
    'bool': l.bool().required(),
    'deeplyNested2': l.schema({
      'foo2': l.string().required(),
      'num2': l.int().required(),
      'bool2': l.bool().required(),
    }).required(),
  }).required(),
}).required();

final flatArraySchema = l.list(flatObjectSchema).required();

final nestedArraySchema = l.list(
  l.schema({
    'number': l.int().required(),
    'negNumber': l.int().required(),
    'infiniteNumber': l.double().required(),
    'string': l.string().required(),
    'longString': l.string().required(),
    'boolean': l.bool().required(),
    'deeplyNested': l.list(
      l.schema({
        'foo': l.string().required(),
        'num': l.int().required(),
        'bool': l.bool().required(),
      }).required(),
    ).required(),
  }).required(),
).required();

final deeplyNestedArraySchema = l.list(
  l.schema({
    'number': l.int().required(),
    'negNumber': l.int().required(),
    'infiniteNumber': l.double().required(),
    'string': l.string().required(),
    'longString': l.string().required(),
    'boolean': l.bool().required(),
    'deeplyNested': l.list(
      l.schema({
        'foo': l.string().required(),
        'num': l.int().required(),
        'bool': l.bool().required(),
        'deeplyNested2': l.list(
          l.schema({
            'foo2': l.string().required(),
            'num2': l.int().required(),
            'bool2': l.bool().required(),
          }).required(),
        ).required(),
      }).required(),
    ).required(),
  }).required(),
).required();

class LuthorBench extends Package {
  @override
  String get name => 'luthor';

  @override
  bool isValidResult(Object? result) => result is ValidationSuccess;

  @override
  Object? parseFlatObject(Map<String, dynamic> json) =>
      flatObjectSchema.validate(json);

  @override
  Object? parseNestedObject(Map<String, dynamic> json) =>
      nestedObjectSchema.validate(json);

  @override
  Object? parseDeeplyNestedObject(Map<String, dynamic> json) =>
      deeplyNestedObjectSchema.validate(json);

  @override
  Object? parseFlatArray(List<Map<String, dynamic>> json) =>
      flatArraySchema.validate(json);

  @override
  Object? parseNestedArray(List<Map<String, dynamic>> json) =>
      nestedArraySchema.validate(json);

  @override
  Object? parseDeeplyNestedArray(List<Map<String, dynamic>> json) =>
      deeplyNestedArraySchema.validate(json);
}

Future<void> main() async {
  await LuthorBench().run();
}
