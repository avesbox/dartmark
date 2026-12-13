import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  final port = int.parse(Platform.environment['PORT'] ?? '8081');
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  print('listening on $port');

  await for (final request in server) {
    if (request.uri.path == '/health') {
      request.response
        ..statusCode = HttpStatus.ok
        ..write('ok');
      await request.response.close();
      continue;
    }

    // Parse and re-encode JSON body to match all other HTTP framework benchmarks.
    final rawBody = await utf8.decoder.bind(request).join();
    final decoded = jsonDecode(rawBody.isEmpty ? '{}' : rawBody);
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(decoded));
    await request.response.close();
  }
}
