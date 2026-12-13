import 'dart:convert';

import 'package:loxia/loxia.dart';
import 'package:loxia_bench/loxia_bench.dart';

Future<void> main() async {
  // Preflight correctness verification on an isolated in-memory database.
  await _preflight();

  final ds = DataSource(
    InMemoryDataSourceOptions(
      entities: [User.entity],
      synchronize: true,
    ),
  );
  await ds.init();
  final users = ds.getRepository<User>();

  // Warmup before measurement.
  await users.insert(UserInsertDto(name: 'Warmup'));
  await users.findBy();
  await users.update(
    UserUpdateDto(name: 'Warmup Updated'),
    where: UserQuery((q) => q.id.equals(1)),
  );

  final insertStats = await _measure('insert', 10000, () async {
    for (var i = 0; i < 10000; i++) {
      await users.insert(UserInsertDto(name: 'User $i'));
    }
  });
  print(jsonEncode(insertStats));

  final readStats = await _measure('read', 1, () async {
    await users.findBy();
  });
  print(jsonEncode(readStats));

  final updateStats = await _measure('update', 10000, () async {
    for (var i = 0; i < 10000; i++) {
      await users.update(
        UserUpdateDto(name: 'Updated User $i'),
        where: UserQuery((q) => q.id.equals(i + 1)),
      );
    }
  });
  print(jsonEncode(updateStats));
}

Future<void> _preflight() async {
  final ds = DataSource(
    InMemoryDataSourceOptions(
      entities: [User.entity],
      synchronize: true,
    ),
  );
  await ds.init();
  final users = ds.getRepository<User>();
  await users.insert(UserInsertDto(name: 'Preflight'));
  final inserted = await users.findBy();
  if (inserted.length != 1 || inserted.first.name != 'Preflight') {
    throw StateError('loxia preflight insert/read mismatch');
  }
  await users.update(
    UserUpdateDto(name: 'Preflight Updated'),
    where: UserQuery((q) => q.id.equals(inserted.first.id)),
  );
  final updated = await users.findBy();
  if (updated.length != 1 || updated.first.name != 'Preflight Updated') {
    throw StateError('loxia preflight update mismatch');
  }
}

Future<Map<String, dynamic>> _measure(
  String name,
  int opsPerIteration,
  Future<void> Function() action, {
  int iterations = 10,
}) async {
  final sampleMs = <double>[];
  for (var i = 0; i < iterations; i++) {
    final watch = Stopwatch()..start();
    await action();
    watch.stop();
    sampleMs.add(watch.elapsedMicroseconds / 1000.0);
  }

  final sorted = [...sampleMs]..sort();
  final totalTimeMs = sampleMs.reduce((a, b) => a + b);
  final avgTimeMs = totalTimeMs / iterations;
  final opsPerSec =
      totalTimeMs > 0 ? (opsPerIteration * iterations) / (totalTimeMs / 1000.0) : 0.0;

  return {
    'name': name,
    'avgTimeMs': avgTimeMs,
    'p50Ms': _percentile(sorted, 0.50),
    'p95Ms': _percentile(sorted, 0.95),
    'p99Ms': _percentile(sorted, 0.99),
    'opsPerSec': opsPerSec,
    'iterations': iterations,
    'totalTimeMs': totalTimeMs,
  };
}

double _percentile(List<double> sorted, double p) {
  final index = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return sorted[index];
}
