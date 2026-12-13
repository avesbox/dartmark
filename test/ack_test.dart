import 'package:ack/ack.dart';
import 'package:dartmark/src/ack.dart';
import 'package:dartmark/src/objects.dart';
import 'package:test/test.dart';

void main() {
  test('Ack accepts all shared benchmark fixtures', () {
    final bench = AckBench();
    bench.parseFlatObject(flatObject);
    bench.parseNestedObject(nestedObject);
    bench.parseDeeplyNestedObject(deeplyNestedObject);
    bench.parseFlatArray(flatArray);
    bench.parseNestedArray(nestedArray);
    bench.parseDeeplyNestedArray(deeplyNestedArray);
  });

  test('Ack rejects infinity separately from successful benchmarks', () {
    expect(() => Ack.double().parse(double.infinity), throwsA(isA<Exception>()));
  });
}
