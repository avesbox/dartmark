import 'dart:io';

import 'package:dox_core/dox_core.dart';

class _BenchRouter extends Router {
  @override
  void register() {
    Route.get('/health', (DoxRequest req) => 'ok');
    Route.get('/api/echo', (DoxRequest req) => req.body);
  }
}

Future<void> main() async {
  final port = int.parse(Platform.environment['PORT'] ?? '8081');
  final host =
      Platform.environment['HOST'] ?? InternetAddress.loopbackIPv4.address;

  Dox().initialize(
    AppConfig(
      appKey: 'dartmark-dox-benchmark-app-key32',
      host: host,
      serverPort: port,
      totalIsolate: 1,
      routers: <Router>[_BenchRouter()],
    ),
  );

  await Dox().startServer(server: BuiltInServer.ioHttpServer);
}
