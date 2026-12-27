import 'dart:async';
import 'dart:io';

import 'package:fletch/fletch.dart';

final _ctxData = Expando<Map<String, Object?>>('fletchBenchCtx');

Map<String, Object?> _reqCtx(Request req) =>
    _ctxData[req] ??= <String, Object?>{};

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

FutureOr<void> _requestIdMw(
  Request req,
  Response res,
  NextFunction next,
) async {
  final requestId = req.headers.value('x-request-id') ?? 'generated';
  _reqCtx(req)['requestId'] = requestId;
  res.headers['x-request-id'] = requestId;
  await next();
}

FutureOr<void> _corsMw(Request req, Response res, NextFunction next) async {
  final origin = req.headers.value('origin') ?? '*';
  res.headers['access-control-allow-origin'] = origin;
  res.headers['vary'] = 'Origin';
  await next();
}

FutureOr<void> _authMw(Request req, Response res, NextFunction next) async {
  if (req.headers.value('authorization') != 'Bearer bench-secret-token') {
    res.json(const {'error': 'unauthorized'}, statusCode: 401);
    return;
  }
  final ctx = _reqCtx(req);
  ctx['userId'] = 'usr-100';
  ctx['role'] = 'admin';
  await next();
}

FutureOr<void> _timingMw(Request req, Response res, NextFunction next) async {
  final sw = Stopwatch()..start();
  await next();
  sw.stop();
  res.headers['x-response-time-us'] = '${sw.elapsedMicroseconds}';
}

Future<void> main() async {
  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final host =
      Platform.environment['HOST'] ?? InternetAddress.loopbackIPv4.address;
  final app = Fletch();

  void noop(Request req, Response res) => res.json(const {'ok': true});

  for (var i = 0; i < 20; i++) {
    app.get('/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
  }
  for (var i = 0; i < 10; i++) {
    app.post('/api/v1/static/p${i.toString().padLeft(2, '0')}', noop);
  }
  app.get('/api/v1/projects/:projectId/tasks/:taskId', noop);
  app.get('/api/v1/teams/:teamId/members/:memberId', noop);
  app.get('/api/v1/accounts/:accountId/invoices/:invoiceId', noop);
  app.get('/api/v1/workspaces/:workspaceId/channels/:channelId', noop);
  app.get('/api/v1/stores/:storeId/products/:productId', noop);
  app.get('/api/v1/clusters/:clusterId/nodes/:nodeId', noop);
  app.get('/api/v1/repos/:owner/:repo/issues/:issueId', noop);
  app.get('/api/v1/regions/:region/zones/:zone/instances/:instanceId', noop);
  app.get('/api/v1/tenants/:tenantId/audit/:eventId', noop);
  app.get('/api/v1/catalog/:category/items/:itemId', noop);
  app.post('/api/v1/projects/:projectId/tasks', noop);
  app.put('/api/v1/projects/:projectId/tasks/:taskId', noop);
  app.delete('/api/v1/projects/:projectId/tasks/:taskId', noop);
  app.post('/api/v1/teams/:teamId/members', noop);
  app.put('/api/v1/teams/:teamId/members/:memberId', noop);
  app.delete('/api/v1/teams/:teamId/members/:memberId', noop);
  app.put('/api/v1/orders/:orderId', noop);
  app.delete('/api/v1/orders/:orderId', noop);

  app.get('/health', (req, res) => res.text('ok'));
  app.get('/plaintext', (req, res) => res.text('Hello, World!'));

  app.get('/api/v1/orgs/:orgId/users/:userId/posts/:postId', (req, res) {
    final q = req.query;
    res.json({
      'orgId': req.params['orgId'] ?? '',
      'userId': req.params['userId'] ?? '',
      'postId': req.params['postId'] ?? '',
      'include': q['include'] ?? '',
      'limit': int.tryParse(q['limit'] ?? '') ?? 20,
      'sort': q['sort'] ?? 'asc',
      'requestId': req.headers.value('x-request-id') ?? '',
      'locale': req.headers.value('accept-language') ?? '',
    });
  });

  app.post('/api/v1/orders', (req, res) async {
    Object? decoded;
    try {
      decoded = await req.body;
    } catch (_) {
      decoded = null;
    }
    final result = _processOrder(decoded);
    if (result == null) {
      res.json(const {'error': 'invalid_order'}, statusCode: 400);
      return;
    }
    res.json(result);
  });

  app.get('/api/v1/feed', (req, res) {
    final limit = int.tryParse(req.query['limit'] ?? '') ?? 100;
    res.json(_buildFeed(limit));
  });

  app.get(
    '/api/v1/protected/profile',
    (req, res) {
      final ctx = _reqCtx(req);
      res.json({
        'userId': ctx['userId'],
        'role': ctx['role'],
        'requestId': ctx['requestId'],
        'authenticated': true,
      });
    },
    middleware: const [_requestIdMw, _corsMw, _authMw, _timingMw],
  );

  await app.listen(port, address: InternetAddress(host));
  print('Server running on http://$host:$port');
}
