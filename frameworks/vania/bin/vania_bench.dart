import 'dart:convert';
import 'dart:io';

import 'package:vania/http/request.dart';
import 'package:vania/http/response.dart';
import 'package:vania/route.dart';
import 'package:vania/service_provider.dart';
import 'package:vania/vania.dart';

class _RouteServiceProvider extends ServiceProvider {
  const _RouteServiceProvider();

  @override
  Future<void> boot() async {}

  @override
  Future<void> register() async {
    Router.get('/health', () => Response(data: 'ok'));
    Router.get('/api/echo', (Request req) async {
      // Vania only auto-extracts request bodies on write methods (POST/PUT/PATCH/DELETE/QUERY).
      final rawBody = await utf8.decoder.bind(req.request).join();
      final body = jsonDecode(rawBody.isEmpty ? '{}' : rawBody);
      return Response.json(body);
    });
  }
}

Future<void> main() async {
  final port = Platform.environment['PORT'] ?? '8081';
  final host =
      Platform.environment['HOST'] ?? InternetAddress.loopbackIPv4.address;

  Env().env['APP_KEY'] ??=
      Platform.environment['APP_KEY'] ?? 'dartmark-vania-benchmark-app-key32';

  await Application().initialize(
    config: <String, dynamic>{
      'providers': <ServiceProvider>[const _RouteServiceProvider()],
    },
    args: <String>['--host', host, '--port', port],
  );
}
