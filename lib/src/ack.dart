import 'package:ack/ack.dart';
import 'package:dartmark/src/package.dart';

final flatObjectSchema = Ack.object({
  'number': Ack.integer(),
  'negNumber': Ack.integer(),
  'infiniteNumber': Ack.double(),
  'string': Ack.string(),
  'longString': Ack.string(),
  'boolean': Ack.boolean(),
});

final nestedObjectSchema = Ack.object({
  'number': Ack.integer(),
  'negNumber': Ack.integer(),
  'infiniteNumber': Ack.double(),
  'string': Ack.string(),
  'longString': Ack.string(),
  'boolean': Ack.boolean(),
  'deeplyNested': Ack.object({
    'foo': Ack.string(),
    'num': Ack.integer(),
    'bool': Ack.boolean(),
  }),
});

final deeplyNestedObjectSchema = Ack.object({
  'number': Ack.integer(),
  'negNumber': Ack.integer(),
  'infiniteNumber': Ack.double(),
  'string': Ack.string(),
  'longString': Ack.string(),
  'boolean': Ack.boolean(),
  'deeplyNested': Ack.object({
    'foo': Ack.string(),
    'num': Ack.integer(),
    'bool': Ack.boolean(),
    'deeplyNested2': Ack.object({
      'foo2': Ack.string(),
      'num2': Ack.integer(),
      'bool2': Ack.boolean(),
    }),
  }),
});

final flatArraySchema = Ack.list(flatObjectSchema);

final nestedArraySchema = Ack.list(
  Ack.object({
    'number': Ack.integer(),
    'negNumber': Ack.integer(),
    'infiniteNumber': Ack.double(),
    'string': Ack.string(),
    'longString': Ack.string(),
    'boolean': Ack.boolean(),
    'deeplyNested': Ack.list(
      Ack.object({
        'foo': Ack.string(),
        'num': Ack.integer(),
        'bool': Ack.boolean(),
      }),
    ),
  }),
);

final deeplyNestedArraySchema = Ack.list(
  Ack.object({
    'number': Ack.integer(),
    'negNumber': Ack.integer(),
    'infiniteNumber': Ack.double(),
    'string': Ack.string(),
    'longString': Ack.string(),
    'boolean': Ack.boolean(),
    'deeplyNested': Ack.list(
      Ack.object({
        'foo': Ack.string(),
        'num': Ack.integer(),
        'bool': Ack.boolean(),
        'deeplyNested2': Ack.list(
          Ack.object({
            'foo2': Ack.string(),
            'num2': Ack.integer(),
            'bool2': Ack.boolean(),
          }),
        ),
      }),
    ),
  }),
);

class AckBench extends Package {
  @override
  String get name => 'ack';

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
  await AckBench().run();
}
