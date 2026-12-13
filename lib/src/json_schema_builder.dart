import 'package:dartmark/src/package.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

const _baseRequired = [
  'number',
  'negNumber',
  'infiniteNumber',
  'string',
  'longString',
  'boolean',
];

const _nestedRequired = ['foo', 'num', 'bool'];
const _deeplyNestedRequired = ['foo2', 'num2', 'bool2'];

final flatObjectSchema = S.object(
  required: _baseRequired,
  properties: {
    'number': S.integer(),
    'negNumber': S.integer(),
    'infiniteNumber': S.number(),
    'string': S.string(),
    'longString': S.string(),
    'boolean': S.boolean(),
  },
);

final nestedObjectSchema = S.object(
  required: [..._baseRequired, 'deeplyNested'],
  properties: {
    'number': S.integer(),
    'negNumber': S.integer(),
    'infiniteNumber': S.number(),
    'string': S.string(),
    'longString': S.string(),
    'boolean': S.boolean(),
    'deeplyNested': S.object(
      required: _nestedRequired,
      properties: {
        'foo': S.string(),
        'num': S.integer(),
        'bool': S.boolean(),
      },
    ),
  },
);

final deeplyNestedObjectSchema = S.object(
  required: [..._baseRequired, 'deeplyNested'],
  properties: {
    'number': S.integer(),
    'negNumber': S.integer(),
    'infiniteNumber': S.number(),
    'string': S.string(),
    'longString': S.string(),
    'boolean': S.boolean(),
    'deeplyNested': S.object(
      required: [..._nestedRequired, 'deeplyNested2'],
      properties: {
        'foo': S.string(),
        'num': S.integer(),
        'bool': S.boolean(),
        'deeplyNested2': S.object(
          required: _deeplyNestedRequired,
          properties: {
            'foo2': S.string(),
            'num2': S.integer(),
            'bool2': S.boolean(),
          },
        ),
      },
    ),
  },
);

final flatArraySchema = S.list(items: flatObjectSchema);

final nestedArraySchema = S.list(
  items: S.object(
    required: [..._baseRequired, 'deeplyNested'],
    properties: {
      'number': S.integer(),
      'negNumber': S.integer(),
      'infiniteNumber': S.number(),
      'string': S.string(),
      'longString': S.string(),
      'boolean': S.boolean(),
      'deeplyNested': S.list(
        items: S.object(
          required: _nestedRequired,
          properties: {
            'foo': S.string(),
            'num': S.integer(),
            'bool': S.boolean(),
          },
        ),
      ),
    },
  ),
);

final deeplyNestedArraySchema = S.list(
  items: S.object(
    required: [..._baseRequired, 'deeplyNested'],
    properties: {
      'number': S.integer(),
      'negNumber': S.integer(),
      'infiniteNumber': S.number(),
      'string': S.string(),
      'longString': S.string(),
      'boolean': S.boolean(),
      'deeplyNested': S.list(
        items: S.object(
          required: [..._nestedRequired, 'deeplyNested2'],
          properties: {
            'foo': S.string(),
            'num': S.integer(),
            'bool': S.boolean(),
            'deeplyNested2': S.list(
              items: S.object(
                required: _deeplyNestedRequired,
                properties: {
                  'foo2': S.string(),
                  'num2': S.integer(),
                  'bool2': S.boolean(),
                },
              ),
            ),
          },
        ),
      ),
    },
  ),
);

class JsonSchemaBuilderBench extends Package {
  @override
  String get name => 'json_schema_builder';

  @override
  bool isValidResult(Object? result) => result is List && result.isEmpty;

  @override
  Object? parseFlatObject(Map<String, dynamic> json) =>
      flatObjectSchema.validateSync(json);

  @override
  Object? parseNestedObject(Map<String, dynamic> json) =>
      nestedObjectSchema.validateSync(json);

  @override
  Object? parseDeeplyNestedObject(Map<String, dynamic> json) =>
      deeplyNestedObjectSchema.validateSync(json);

  @override
  Object? parseFlatArray(List<Map<String, dynamic>> json) =>
      flatArraySchema.validateSync(json);

  @override
  Object? parseNestedArray(List<Map<String, dynamic>> json) =>
      nestedArraySchema.validateSync(json);

  @override
  Object? parseDeeplyNestedArray(List<Map<String, dynamic>> json) =>
      deeplyNestedArraySchema.validateSync(json);
}

Future<void> main() async {
  await JsonSchemaBuilderBench().run();
}
