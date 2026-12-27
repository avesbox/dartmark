import 'dart:async';
import 'dart:io';

import 'package:dox_core/dox_core.dart';

final _ctxData = Expando<Map<String, Object?>>('doxBenchCtx');

Map<String, Object?> _reqCtx(DoxRequest req) =>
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

class _RequestIdMiddleware implements IDoxNextMiddleware {
  const _RequestIdMiddleware();

  @override
  Future<DoxResponse> handle(DoxRequest req, Next next) async {
    final requestId = req.header('x-request-id') ?? 'generated';
    _reqCtx(req)['requestId'] = requestId;
    final res = await next();
    return res.header('x-request-id', requestId);
  }
}

class _CorsMiddleware implements IDoxNextMiddleware {
  const _CorsMiddleware();

  @override
  Future<DoxResponse> handle(DoxRequest req, Next next) async {
    final origin = req.header('origin') ?? '*';
    final res = await next();
    return res
        .header('access-control-allow-origin', origin)
        .header('vary', 'Origin');
  }
}

class _AuthMiddleware implements IDoxNextMiddleware {
  const _AuthMiddleware();

  @override
  Future<DoxResponse> handle(DoxRequest req, Next next) async {
    if (req.header('authorization') != 'Bearer bench-secret-token') {
      return DoxResponse(const {'error': 'unauthorized'}).statusCode(401);
    }
    final ctx = _reqCtx(req);
    ctx['userId'] = 'usr-100';
    ctx['role'] = 'admin';
    return next();
  }
}

class _TimingMiddleware implements IDoxNextMiddleware {
  const _TimingMiddleware();

  @override
  Future<DoxResponse> handle(DoxRequest req, Next next) async {
    final sw = Stopwatch()..start();
    final res = await next();
    sw.stop();
    return res.header('x-response-time-us', '${sw.elapsedMicroseconds}');
  }
}

class _BenchRouter extends Router {
  @override
  void register() {
    Map<String, Object?> noop(DoxRequest req) => const {'ok': true};

    for (var i = 0; i < 20; i++) {
      Route.get('/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
    }
    for (var i = 0; i < 10; i++) {
      Route.post('/api/v1/static/p${i.toString().padLeft(2, '0')}', noop);
    }
    Route.get('/api/v1/projects/{projectId}/tasks/{taskId}', noop);
    Route.get('/api/v1/teams/{teamId}/members/{memberId}', noop);
    Route.get('/api/v1/accounts/{accountId}/invoices/{invoiceId}', noop);
    Route.get('/api/v1/workspaces/{workspaceId}/channels/{channelId}', noop);
    Route.get('/api/v1/stores/{storeId}/products/{productId}', noop);
    Route.get('/api/v1/clusters/{clusterId}/nodes/{nodeId}', noop);
    Route.get('/api/v1/repos/{owner}/{repo}/issues/{issueId}', noop);
    Route.get(
      '/api/v1/regions/{region}/zones/{zone}/instances/{instanceId}',
      noop,
    );
    Route.get('/api/v1/tenants/{tenantId}/audit/{eventId}', noop);
    Route.get('/api/v1/catalog/{category}/items/{itemId}', noop);
    Route.post('/api/v1/projects/{projectId}/tasks', noop);
    Route.put('/api/v1/projects/{projectId}/tasks/{taskId}', noop);
    Route.delete('/api/v1/projects/{projectId}/tasks/{taskId}', noop);
    Route.post('/api/v1/teams/{teamId}/members', noop);
    Route.put('/api/v1/teams/{teamId}/members/{memberId}', noop);
    Route.delete('/api/v1/teams/{teamId}/members/{memberId}', noop);
    Route.put('/api/v1/orders/{orderId}', noop);
    Route.delete('/api/v1/orders/{orderId}', noop);

    Route.get('/health', (DoxRequest req) => 'ok');
    Route.get(
      '/plaintext',
      (DoxRequest req) => DoxResponse('Hello, World!')
          .header(HttpHeaders.contentTypeHeader, 'text/plain; charset=utf-8'),
    );

    Route.get(
      '/api/v1/orgs/{orgId}/users/{userId}/posts/{postId}',
      (DoxRequest req) {
        final q = req.query;
        return {
          'orgId': req.param['orgId']?.toString() ?? '',
          'userId': req.param['userId']?.toString() ?? '',
          'postId': req.param['postId']?.toString() ?? '',
          'include': q['include']?.toString() ?? '',
          'limit': int.tryParse(q['limit']?.toString() ?? '') ?? 20,
          'sort': q['sort']?.toString() ?? 'asc',
          'requestId': req.header('x-request-id') ?? '',
          'locale': req.header('accept-language') ?? '',
        };
      },
    );

    Route.post('/api/v1/orders', (DoxRequest req) {
      final result = _processOrder(req.body);
      if (result == null) {
        return DoxResponse(const {'error': 'invalid_order'}).statusCode(400);
      }
      return result;
    });

    Route.get('/api/v1/feed', (DoxRequest req) {
      final limit =
          int.tryParse(req.query['limit']?.toString() ?? '') ?? 100;
      return _buildFeed(limit);
    });

    Route.middleware(
      const <dynamic>[
        _RequestIdMiddleware(),
        _CorsMiddleware(),
        _AuthMiddleware(),
        _TimingMiddleware(),
      ],
      () {
        Route.get('/api/v1/protected/profile', (DoxRequest req) {
          final ctx = _reqCtx(req);
          return {
            'userId': ctx['userId'],
            'role': ctx['role'],
            'requestId': ctx['requestId'],
            'authenticated': true,
          };
        });
      },
    );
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
