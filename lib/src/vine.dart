import 'package:dartmark/src/package.dart';
import 'package:vine/vine.dart';

Validator _compileFlatObject() => vine.compile(
      vine.object({
        'number': vine.number().integer(),
        'negNumber': vine.number().integer(),
        'infiniteNumber': vine.number().double(),
        'string': vine.string(),
        'longString': vine.string(),
        'boolean': vine.boolean(),
      }),
    );

Validator _compileNestedObject() => vine.compile(
      vine.object({
        'number': vine.number().integer(),
        'negNumber': vine.number().integer(),
        'infiniteNumber': vine.number().double(),
        'string': vine.string(),
        'longString': vine.string(),
        'boolean': vine.boolean(),
        'deeplyNested': vine.object({
          'foo': vine.string(),
          'num': vine.number().integer(),
          'bool': vine.boolean(),
        }),
      }),
    );

Validator _compileDeeplyNestedObject() => vine.compile(
      vine.object({
        'number': vine.number().integer(),
        'negNumber': vine.number().integer(),
        'infiniteNumber': vine.number().double(),
        'string': vine.string(),
        'longString': vine.string(),
        'boolean': vine.boolean(),
        'deeplyNested': vine.object({
          'foo': vine.string(),
          'num': vine.number().integer(),
          'bool': vine.boolean(),
          'deeplyNested2': vine.object({
            'foo2': vine.string(),
            'num2': vine.number().integer(),
            'bool2': vine.boolean(),
          }),
        }),
      }),
    );

Validator _compileFlatArray() => vine.compile(
      vine.array(
        vine.object({
          'number': vine.number().integer(),
          'negNumber': vine.number().integer(),
          'infiniteNumber': vine.number().double(),
          'string': vine.string(),
          'longString': vine.string(),
          'boolean': vine.boolean(),
        }),
      ),
    );

Validator _compileNestedArray() => vine.compile(
      vine.array(
        vine.object({
          'number': vine.number().integer(),
          'negNumber': vine.number().integer(),
          'infiniteNumber': vine.number().double(),
          'string': vine.string(),
          'longString': vine.string(),
          'boolean': vine.boolean(),
          'deeplyNested': vine.array(
            vine.object({
              'foo': vine.string(),
              'num': vine.number().integer(),
              'bool': vine.boolean(),
            }),
          ),
        }),
      ),
    );

Validator _compileDeeplyNestedArray() => vine.compile(
      vine.array(
        vine.object({
          'number': vine.number().integer(),
          'negNumber': vine.number().integer(),
          'infiniteNumber': vine.number().double(),
          'string': vine.string(),
          'longString': vine.string(),
          'boolean': vine.boolean(),
          'deeplyNested': vine.array(
            vine.object({
              'foo': vine.string(),
              'num': vine.number().integer(),
              'bool': vine.boolean(),
              'deeplyNested2': vine.array(
                vine.object({
                  'foo2': vine.string(),
                  'num2': vine.number().integer(),
                  'bool2': vine.boolean(),
                }),
              ),
            }),
          ),
        }),
      ),
    );

final parseFlatObjectValidator = _compileFlatObject();
final parseNestedObjectValidator = _compileNestedObject();
final parseDeeplyNestedObjectValidator = _compileDeeplyNestedObject();
final parseFlatArrayValidator = _compileFlatArray();
final parseNestedArrayValidator = _compileNestedArray();
final parseDeeplyNestedArrayValidator = _compileDeeplyNestedArray();

class VineBench extends Package {
  @override
  String get name => 'vine';

  @override
  Object? parseFlatObject(Map<String, dynamic> json) =>
      parseFlatObjectValidator.validate(json);

  @override
  Object? parseNestedObject(Map<String, dynamic> json) =>
      parseNestedObjectValidator.validate(json);

  @override
  Object? parseDeeplyNestedObject(Map<String, dynamic> json) =>
      parseDeeplyNestedObjectValidator.validate(json);

  @override
  Object? parseFlatArray(List<Map<String, dynamic>> json) =>
      parseFlatArrayValidator.validate(json);

  @override
  Object? parseNestedArray(List<Map<String, dynamic>> json) =>
      parseNestedArrayValidator.validate(json);

  @override
  Object? parseDeeplyNestedArray(List<Map<String, dynamic>> json) =>
      parseDeeplyNestedArrayValidator.validate(json);

  // Vine 1.8.0 retains failure diagnostics on a compiled validator instance,
  // so invalid-input preflight runs against a fresh validator.
  @override
  bool rejectsInvalid(String caseName, Object payload) {
    final fresh = switch (caseName) {
      'flat_object' => _compileFlatObject(),
      'nested_object' => _compileNestedObject(),
      'deeply_nested_object' => _compileDeeplyNestedObject(),
      'flat_array' => _compileFlatArray(),
      'nested_array' => _compileNestedArray(),
      'deeply_nested_array' => _compileDeeplyNestedArray(),
      _ => throw ArgumentError('Unknown benchmark case: $caseName'),
    };
    try {
      fresh.validate(payload);
      return false;
    } catch (_) {
      return true;
    }
  }
}

Future<void> main() async {
  await VineBench().run();
}
