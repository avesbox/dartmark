import 'dart:io';

import 'package:netto/netto.dart';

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

Middleware _requestIdMiddleware() => (Handler next) => (Ctx ctx) async {
      final requestId = ctx.request.header('x-request-id') ?? 'generated';
      ctx.extras['requestId'] = requestId;
      ctx.response.headers.set('x-request-id', requestId);
      await next(ctx);
    };

Middleware _corsMiddleware() => (Handler next) => (Ctx ctx) async {
      final origin = ctx.request.header('origin') ?? '*';
      ctx.response.headers.set('access-control-allow-origin', origin);
      ctx.response.headers.set('vary', 'Origin');
      await next(ctx);
    };

Middleware _authMiddleware() => (Handler next) => (Ctx ctx) async {
      if (ctx.request.header('authorization') != 'Bearer bench-secret-token') {
        ctx.response.json(
          const {'error': 'unauthorized'},
          status: HttpStatus.unauthorized,
        );
        return;
      }
      ctx.extras['userId'] = 'usr-100';
      ctx.extras['role'] = 'admin';
      await next(ctx);
    };

Middleware _timingMiddleware() => (Handler next) => (Ctx ctx) async {
      final sw = Stopwatch()..start();
      await next(ctx);
      sw.stop();
      ctx.response.headers.set('x-response-time-us', '${sw.elapsedMicroseconds}');
    };

Future<void> main(List<String> arguments) async {
  final app = Netto();
  void noop(Ctx ctx) => ctx.response.json(const {'ok': true});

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

  app
    ..get('/health', (ctx) => ctx.response.string('ok'))
    ..get('/plaintext', (ctx) => ctx.response.string('Hello, World!'))
    ..get('/api/v1/orgs/:orgId/users/:userId/posts/:postId', (ctx) {
      final q = ctx.request.queryParameters;
      ctx.response.json({
        'orgId': ctx.request.pathParameter('orgId'),
        'userId': ctx.request.pathParameter('userId'),
        'postId': ctx.request.pathParameter('postId'),
        'include': q['include'] ?? '',
        'limit': int.tryParse(q['limit'] ?? '') ?? 20,
        'sort': q['sort'] ?? 'asc',
        'requestId': ctx.request.header('x-request-id') ?? '',
        'locale': ctx.request.header('accept-language') ?? '',
      });
    })
    ..post('/api/v1/orders', (ctx) async {
      Object? decoded;
      try {
        decoded = await ctx.request.body.json();
      } catch (_) {
        decoded = null;
      }
      final result = _processOrder(decoded);
      if (result == null) {
        ctx.response.json(
          const {'error': 'invalid_order'},
          status: HttpStatus.badRequest,
        );
        return;
      }
      ctx.response.json(result);
    })
    ..get('/api/v1/feed', (ctx) {
      final limit =
          int.tryParse(ctx.request.queryParameters['limit'] ?? '') ?? 100;
      ctx.response.json(_buildFeed(limit));
    });

  final protected = app.group('/api/v1/protected')
    ..use(_requestIdMiddleware())
    ..use(_corsMiddleware())
    ..use(_authMiddleware())
    ..use(_timingMiddleware());

  protected.get('/profile', (ctx) {
    ctx.response.json({
      'userId': ctx.extras['userId'],
      'role': ctx.extras['role'],
      'requestId': ctx.extras['requestId'],
      'authenticated': true,
    });
  });

  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  await app.serve(InternetAddress.loopbackIPv4, port);
}
