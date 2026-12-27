import 'dart:convert';
import 'dart:io';

import 'package:relic/relic.dart';

final _requestIdProp = ContextProperty<String>('requestId');
final _userIdProp = ContextProperty<String>('userId');
final _roleProp = ContextProperty<String>('role');

const _orgIdParam = PathParam<String>(#orgId, _identity);
const _userIdParam = PathParam<String>(#userId, _identity);
const _postIdParam = PathParam<String>(#postId, _identity);
String _identity(String v) => v;

Response _jsonResponse(int statusCode, Object data, [Headers? headers]) =>
    Response(
      statusCode,
      body: Body.fromString(jsonEncode(data), mimeType: MimeType.json),
      headers: headers,
    );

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

Middleware _requestIdMiddleware() => (Handler next) => (Request req) async {
      final requestId = req.headers['x-request-id']?.firstOrNull ?? 'generated';
      _requestIdProp[req] = requestId;
      final result = await next(req);
      if (result is Response) {
        return result.copyWith(
          headers: result.headers.transform((h) {
            h['x-request-id'] = [requestId];
          }),
        );
      }
      return result;
    };

Middleware _corsMiddleware() => (Handler next) => (Request req) async {
      final origin = req.headers['origin']?.firstOrNull ?? '*';
      final result = await next(req);
      if (result is Response) {
        return result.copyWith(
          headers: result.headers.transform((h) {
            h['access-control-allow-origin'] = [origin];
            h['vary'] = ['Origin'];
          }),
        );
      }
      return result;
    };

Middleware _authMiddleware() => (Handler next) => (Request req) async {
      final auth = req.headers['authorization']?.firstOrNull;
      if (auth != 'Bearer bench-secret-token') {
        return _jsonResponse(401, const {'error': 'unauthorized'});
      }
      _userIdProp[req] = 'usr-100';
      _roleProp[req] = 'admin';
      return next(req);
    };

Middleware _timingMiddleware() => (Handler next) => (Request req) async {
      final sw = Stopwatch()..start();
      final result = await next(req);
      sw.stop();
      if (result is Response) {
        return result.copyWith(
          headers: result.headers.transform((h) {
            h['x-response-time-us'] = ['${sw.elapsedMicroseconds}'];
          }),
        );
      }
      return result;
    };

Future<void> main(List<String> arguments) async {
  final app = RelicApp();
  Response noop(Request req) => _jsonResponse(200, const {'ok': true});

  for (var i = 0; i < 20; i++) {
    app.get('/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
  }
  for (var i = 0; i < 10; i++) {
    app.post('/api/v1/static/p${i.toString().padLeft(2, '0')}', noop);
  }
  app
    ..get('/api/v1/projects/:projectId/tasks/:taskId', noop)
    ..get('/api/v1/teams/:teamId/members/:memberId', noop)
    ..get('/api/v1/accounts/:accountId/invoices/:invoiceId', noop)
    ..get('/api/v1/workspaces/:workspaceId/channels/:channelId', noop)
    ..get('/api/v1/stores/:storeId/products/:productId', noop)
    ..get('/api/v1/clusters/:clusterId/nodes/:nodeId', noop)
    ..get('/api/v1/repos/:owner/:repo/issues/:issueId', noop)
    ..get('/api/v1/regions/:region/zones/:zone/instances/:instanceId', noop)
    ..get('/api/v1/tenants/:tenantId/audit/:eventId', noop)
    ..get('/api/v1/catalog/:category/items/:itemId', noop)
    ..post('/api/v1/projects/:projectId/tasks', noop)
    ..put('/api/v1/projects/:projectId/tasks/:taskId', noop)
    ..delete('/api/v1/projects/:projectId/tasks/:taskId', noop)
    ..post('/api/v1/teams/:teamId/members', noop)
    ..put('/api/v1/teams/:teamId/members/:memberId', noop)
    ..delete('/api/v1/teams/:teamId/members/:memberId', noop)
    ..put('/api/v1/orders/:orderId', noop)
    ..delete('/api/v1/orders/:orderId', noop);

  app.get('/health', (req) => Response.ok(body: Body.fromString('ok')));
  app.get(
    '/plaintext',
    (req) => Response.ok(
      body: Body.fromString('Hello, World!', mimeType: MimeType.plainText),
    ),
  );

  app.get('/api/v1/orgs/:orgId/users/:userId/posts/:postId', (req) {
    final q = req.url.queryParameters;
    return _jsonResponse(200, {
      'orgId': req.pathParameters.get(_orgIdParam),
      'userId': req.pathParameters.get(_userIdParam),
      'postId': req.pathParameters.get(_postIdParam),
      'include': q['include'] ?? '',
      'limit': int.tryParse(q['limit'] ?? '') ?? 20,
      'sort': q['sort'] ?? 'asc',
      'requestId': req.headers['x-request-id']?.firstOrNull ?? '',
      'locale': req.headers['accept-language']?.firstOrNull ?? '',
    });
  });

  app.post('/api/v1/orders', (req) async {
    final raw = await req.readAsString();
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
    final result = _processOrder(decoded);
    if (result == null) {
      return _jsonResponse(400, const {'error': 'invalid_order'});
    }
    return _jsonResponse(200, result);
  });

  app.get('/api/v1/feed', (req) {
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '') ?? 100;
    return _jsonResponse(200, _buildFeed(limit));
  });

  app
    ..use('/api/v1/protected', _requestIdMiddleware())
    ..use('/api/v1/protected', _corsMiddleware())
    ..use('/api/v1/protected', _authMiddleware())
    ..use('/api/v1/protected', _timingMiddleware())
    ..get('/api/v1/protected/profile', (req) {
      return _jsonResponse(200, {
        'userId': _userIdProp.get(req),
        'role': _roleProp.get(req),
        'requestId': _requestIdProp.get(req),
        'authenticated': true,
      });
    });

  await app.serve(port: int.parse(Platform.environment['PORT'] ?? '8080'));
}
