import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';

class _RequestMeta {
  final String requestId;
  const _RequestMeta(this.requestId);
}

class _AuthUser {
  final String id;
  final String role;
  const _AuthUser(this.id, this.role);
}

Map<String, Object?>? _processOrder(Object? decoded) {
  if (decoded is! Map) return null;
  final orderId = decoded['orderId'];
  final currency = decoded['currency'];
  final customer = decoded['customer'];
  final items = decoded['items'];
  if (orderId is! String || orderId.isEmpty) return null;
  if (currency is! String || currency.isEmpty) return null;
  if (customer is! Map) return null;
  final customerId = customer['id'];
  final email = customer['email'];
  if (customerId is! String || customerId.isEmpty) return null;
  if (email is! String || !email.contains('@')) return null;
  if (items is! List || items.isEmpty) return null;

  var itemCount = 0;
  var subtotalCents = 0;
  for (final rawItem in items) {
    if (rawItem is! Map) return null;
    final qty = rawItem['quantity'];
    final price = rawItem['unitPriceCents'];
    if (qty is! num || qty <= 0) return null;
    if (price is! num || price < 0) return null;
    final q = qty.toInt();
    final p = price.toInt();
    itemCount += q;
    subtotalCents += q * p;
  }

  return {
    'orderId': orderId,
    'customerId': customerId,
    'lineItems': items.length,
    'itemCount': itemCount,
    'subtotalCents': subtotalCents,
    'currency': currency,
    'status': 'accepted',
  };
}

Map<String, Object?> _buildFeed(int rawLimit) {
  final limit = rawLimit.clamp(1, 200);
  final items = List<Map<String, Object?>>.generate(limit, (i) {
    final id = i + 1;
    return {
      'id': id,
      'slug': 'benchmark-article-$id',
      'title': 'Performance Analysis Report #$id for Server-Side Dart',
      'author': {
        'id': 'author-${(i % 10) + 1}',
        'name': 'Engineer ${(i % 10) + 1}',
        'handle': '@eng${(i % 10) + 1}',
      },
      'tags': ['dart', 'http', 'benchmark', 'tier-${i % 4}'],
      'metrics': {
        'views': 1000 + id * 37,
        'likes': 50 + id * 3,
        'comments': 5 + (id % 19),
      },
      'summary':
          'Structured feed entry #$id measuring dynamic JSON serialization, allocation rate, and GC tail latency under concurrent load.',
      'publishedAt':
          '2026-01-${((i % 28) + 1).toString().padLeft(2, '0')}T12:00:00Z',
    };
  });
  return {'count': limit, 'items': items};
}

Handler _requestIdMiddleware(Handler handler) => (RequestContext context) async {
      final requestId = context.request.headers['x-request-id'] ?? 'generated';
      final response = await handler(
        context.provide<_RequestMeta>(() => _RequestMeta(requestId)),
      );
      return response.copyWith(
        headers: {...response.headers, 'x-request-id': requestId},
      );
    };

Handler _corsMiddleware(Handler handler) => (RequestContext context) async {
      final origin = context.request.headers['origin'] ?? '*';
      final response = await handler(context);
      return response.copyWith(
        headers: {
          ...response.headers,
          'access-control-allow-origin': origin,
          'vary': 'Origin',
        },
      );
    };

Handler _authMiddleware(Handler handler) => (RequestContext context) async {
      if (context.request.headers['authorization'] !=
          'Bearer bench-secret-token') {
        return Response.json(
          statusCode: HttpStatus.unauthorized,
          body: const {'error': 'unauthorized'},
        );
      }
      return handler(
        context.provide<_AuthUser>(() => const _AuthUser('usr-100', 'admin')),
      );
    };

Handler _timingMiddleware(Handler handler) => (RequestContext context) async {
      final sw = Stopwatch()..start();
      final response = await handler(context);
      sw.stop();
      return response.copyWith(
        headers: {
          ...response.headers,
          'x-response-time-us': '${sw.elapsedMicroseconds}',
        },
      );
    };

Future<void> main(List<String> args) async {
  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final host =
      Platform.environment['HOST'] ?? InternetAddress.loopbackIPv4.address;

  final router = Router();
  Response noop(RequestContext context) => Response.json(body: const {'ok': true});
  Response noop1(RequestContext context, String _) =>
      Response.json(body: const {'ok': true});
  Response noop2(RequestContext context, String _, String _) =>
      Response.json(body: const {'ok': true});
  Response noop3(RequestContext context, String _, String _, String _) =>
      Response.json(body: const {'ok': true});

  for (var i = 0; i < 20; i++) {
    router.get('/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
  }
  for (var i = 0; i < 10; i++) {
    router.post('/api/v1/static/p${i.toString().padLeft(2, '0')}', noop);
  }
  router
    ..get('/api/v1/projects/<projectId>/tasks/<taskId>', noop2)
    ..get('/api/v1/teams/<teamId>/members/<memberId>', noop2)
    ..get('/api/v1/accounts/<accountId>/invoices/<invoiceId>', noop2)
    ..get('/api/v1/workspaces/<workspaceId>/channels/<channelId>', noop2)
    ..get('/api/v1/stores/<storeId>/products/<productId>', noop2)
    ..get('/api/v1/clusters/<clusterId>/nodes/<nodeId>', noop2)
    ..get('/api/v1/repos/<owner>/<repo>/issues/<issueId>', noop3)
    ..get('/api/v1/regions/<region>/zones/<zone>/instances/<instanceId>', noop3)
    ..get('/api/v1/tenants/<tenantId>/audit/<eventId>', noop2)
    ..get('/api/v1/catalog/<category>/items/<itemId>', noop2)
    ..post('/api/v1/projects/<projectId>/tasks', noop1)
    ..put('/api/v1/projects/<projectId>/tasks/<taskId>', noop2)
    ..delete('/api/v1/projects/<projectId>/tasks/<taskId>', noop2)
    ..post('/api/v1/teams/<teamId>/members', noop1)
    ..put('/api/v1/teams/<teamId>/members/<memberId>', noop2)
    ..delete('/api/v1/teams/<teamId>/members/<memberId>', noop2)
    ..put('/api/v1/orders/<orderId>', noop1)
    ..delete('/api/v1/orders/<orderId>', noop1);

  router.get('/health', (context) => Response(body: 'ok'));
  router.get(
    '/plaintext',
    (context) => Response(
      body: 'Hello, World!',
      headers: const {'content-type': 'text/plain; charset=utf-8'},
    ),
  );

  router.get(
    '/api/v1/orgs/<orgId>/users/<userId>/posts/<postId>',
    (RequestContext context, String orgId, String userId, String postId) {
      final q = context.request.uri.queryParameters;
      return Response.json(body: {
        'orgId': orgId,
        'userId': userId,
        'postId': postId,
        'include': q['include'] ?? '',
        'limit': int.tryParse(q['limit'] ?? '') ?? 20,
        'sort': q['sort'] ?? 'asc',
        'requestId': context.request.headers['x-request-id'] ?? '',
        'locale': context.request.headers['accept-language'] ?? '',
      });
    },
  );

  router.post('/api/v1/orders', (RequestContext context) async {
    final raw = await context.request.body();
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
    final result = _processOrder(decoded);
    if (result == null) {
      return Response.json(
        statusCode: HttpStatus.badRequest,
        body: const {'error': 'invalid_order'},
      );
    }
    return Response.json(body: result);
  });

  router.get('/api/v1/feed', (RequestContext context) {
    final limit =
        int.tryParse(context.request.uri.queryParameters['limit'] ?? '') ?? 100;
    return Response.json(body: _buildFeed(limit));
  });

  final protectedHandler = const Pipeline()
      .addMiddleware(_requestIdMiddleware)
      .addMiddleware(_corsMiddleware)
      .addMiddleware(_authMiddleware)
      .addMiddleware(_timingMiddleware)
      .addHandler((RequestContext context) {
    final user = context.read<_AuthUser>();
    final meta = context.read<_RequestMeta>();
    return Response.json(body: {
      'userId': user.id,
      'role': user.role,
      'requestId': meta.requestId,
      'authenticated': true,
    });
  });

  router.get('/api/v1/protected/profile', protectedHandler);

  final server = await serve(router.call, host, port);
  print('Serving at http://${server.address.host}:${server.port}');
}
