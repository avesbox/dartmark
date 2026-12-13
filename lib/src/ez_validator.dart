import 'package:dartmark/src/package.dart';
import 'package:ez_validator/ez_validator.dart';

EzValidator<int> _intField() => EzValidator<int>().required().isType(int);
EzValidator<double> _doubleField() =>
    EzValidator<double>().required().isType(double);
EzValidator<String> _stringField() =>
    EzValidator<String>().required().isType(String);
EzValidator<bool> _boolField() => EzValidator<bool>().required().isType(bool);

final flatObjectSchema = EzSchema.shape({
  'number': _intField(),
  'negNumber': _intField(),
  'infiniteNumber': _doubleField(),
  'string': _stringField(),
  'longString': _stringField(),
  'boolean': _boolField(),
}, fillSchema: false);

final nestedObjectSchema = EzSchema.shape({
  'number': _intField(),
  'negNumber': _intField(),
  'infiniteNumber': _doubleField(),
  'string': _stringField(),
  'longString': _stringField(),
  'boolean': _boolField(),
  'deeplyNested': EzValidator<Map<String, dynamic>>().required().schema(
        EzSchema.shape({
          'foo': _stringField(),
          'num': _intField(),
          'bool': _boolField(),
        }, fillSchema: false),
      ),
}, fillSchema: false);

final deeplyNestedObjectSchema = EzSchema.shape({
  'number': _intField(),
  'negNumber': _intField(),
  'infiniteNumber': _doubleField(),
  'string': _stringField(),
  'longString': _stringField(),
  'boolean': _boolField(),
  'deeplyNested': EzValidator<Map<String, dynamic>>().required().schema(
        EzSchema.shape({
          'foo': _stringField(),
          'num': _intField(),
          'bool': _boolField(),
          'deeplyNested2': EzValidator<Map<String, dynamic>>()
              .required()
              .schema(
                EzSchema.shape({
                  'foo2': _stringField(),
                  'num2': _intField(),
                  'bool2': _boolField(),
                }, fillSchema: false),
              ),
        }, fillSchema: false),
      ),
}, fillSchema: false);

final flatArraySchema = EzValidator<List<Map<String, dynamic>>>().arrayOf(
  EzValidator<Map<String, dynamic>>().schema(flatObjectSchema),
);

final nestedArraySchema = EzValidator<List<Map<String, dynamic>>>().arrayOf(
  EzValidator<Map<String, dynamic>>().schema(
    EzSchema.shape({
      'number': _intField(),
      'negNumber': _intField(),
      'infiniteNumber': _doubleField(),
      'string': _stringField(),
      'longString': _stringField(),
      'boolean': _boolField(),
      'deeplyNested': EzValidator<List<Map<String, dynamic>>>().arrayOf(
        EzValidator<Map<String, dynamic>>().schema(
          EzSchema.shape({
            'foo': _stringField(),
            'num': _intField(),
            'bool': _boolField(),
          }, fillSchema: false),
        ),
      ),
    }, fillSchema: false),
  ),
);

final deeplyNestedArraySchema =
    EzValidator<List<Map<String, dynamic>>>().arrayOf(
  EzValidator<Map<String, dynamic>>().schema(
    EzSchema.shape({
      'number': _intField(),
      'negNumber': _intField(),
      'infiniteNumber': _doubleField(),
      'string': _stringField(),
      'longString': _stringField(),
      'boolean': _boolField(),
      'deeplyNested': EzValidator<List<Map<String, dynamic>>>().arrayOf(
        EzValidator<Map<String, dynamic>>().schema(
          EzSchema.shape({
            'foo': _stringField(),
            'num': _intField(),
            'bool': _boolField(),
            'deeplyNested2':
                EzValidator<List<Map<String, dynamic>>>().arrayOf(
              EzValidator<Map<String, dynamic>>().schema(
                EzSchema.shape({
                  'foo2': _stringField(),
                  'num2': _intField(),
                  'bool2': _boolField(),
                }, fillSchema: false),
              ),
            ),
          }, fillSchema: false),
        ),
      ),
    }, fillSchema: false),
  ),
);

class EzValidatorBench extends Package {
  @override
  String get name => 'ez_validator';

  @override
  bool isValidResult(Object? result) {
    if (result is (Map<dynamic, dynamic>, Map<dynamic, dynamic>)) {
      return result.$2.isEmpty;
    }
    return result == null;
  }

  @override
  String? warningForCase(String caseName) {
    if (caseName.endsWith('_array')) {
      return "The benchmark results for '$caseName' may be less reliable due to the different validation method used. All the other benchmarks from 'ez_validator' use 'validateSync', while this one uses 'validate'";
    }
    return null;
  }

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
      flatArraySchema.validate(json);

  @override
  Object? parseNestedArray(List<Map<String, dynamic>> json) =>
      nestedArraySchema.validate(json);

  @override
  Object? parseDeeplyNestedArray(List<Map<String, dynamic>> json) =>
      deeplyNestedArraySchema.validate(json);
}

Future<void> main() async {
  await EzValidatorBench().run();
}
