import 'dart:io';

import 'package:vania/http/middleware.dart';
import 'package:vania/http/request.dart';
import 'package:vania/http/response.dart';
import 'package:vania/route.dart';
import 'package:vania/service_provider.dart';
import 'package:vania/vania.dart';

final _ctxData = Expando<Map<String, Object?>>('vaniaBenchCtx');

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

class _RequestIdMiddleware extends Middleware {
  @override
  Future<void> process(Request req, Next next) async {
    final requestId = req.header('x-request-id') ?? 'generated';
    _reqCtx(req)['requestId'] = requestId;
    req.response.headers.set('x-request-id', requestId);
    await next();
  }
}

class _CorsMiddleware extends Middleware {
  @override
  Future<void> process(Request req, Next next) async {
    final origin = req.header('origin') ?? '*';
    req.response.headers.set('access-control-allow-origin', origin);
    req.response.headers.set('vary', 'Origin');
    await next();
  }
}

class _AuthMiddleware extends Middleware {
  @override
  Future<void> process(Request req, Next next) async {
    if (req.header('authorization') != 'Bearer bench-secret-token') {
      await Response.json(const {'error': 'unauthorized'}, 401)
          .makeResponse(req.response);
      return;
    }
    final ctx = _reqCtx(req);
    ctx['userId'] = 'usr-100';
    ctx['role'] = 'admin';
    await next();
  }
}

class _TimingMiddleware extends Middleware {
  @override
  Future<void> process(Request req, Next next) async {
    final sw = Stopwatch()..start();
    await next();
    sw.stop();
    req.response.headers.set('x-response-time-us', '${sw.elapsedMicroseconds}');
  }
}

class _RouteServiceProvider extends ServiceProvider {
  const _RouteServiceProvider();

  @override
  Future<void> boot() async {}

  @override
  Future<void> register() async {
    Response noop() => Response.json(const {'ok': true});
    Response noop1(Object _) => Response.json(const {'ok': true});
    Response noop2(Object _, Object _) => Response.json(const {'ok': true});
    Response noop3(Object _, Object _, Object _) =>
        Response.json(const {'ok': true});

    for (var i = 0; i < 20; i++) {
      Router.get('/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
    }
    for (var i = 0; i < 10; i++) {
      Router.post('/api/v1/static/p${i.toString().padLeft(2, '0')}', noop);
    }
    Router.get('/api/v1/projects/{projectId}/tasks/{taskId}', noop2);
    Router.get('/api/v1/teams/{teamId}/members/{memberId}', noop2);
    Router.get('/api/v1/accounts/{accountId}/invoices/{invoiceId}', noop2);
    Router.get('/api/v1/workspaces/{workspaceId}/channels/{channelId}', noop2);
    Router.get('/api/v1/stores/{storeId}/products/{productId}', noop2);
    Router.get('/api/v1/clusters/{clusterId}/nodes/{nodeId}', noop2);
    Router.get('/api/v1/repos/{owner}/{repo}/issues/{issueId}', noop3);
    Router.get(
      '/api/v1/regions/{region}/zones/{zone}/instances/{instanceId}',
      noop3,
    );
    Router.get('/api/v1/tenants/{tenantId}/audit/{eventId}', noop2);
    Router.get('/api/v1/catalog/{category}/items/{itemId}', noop2);
    Router.post('/api/v1/projects/{projectId}/tasks', noop1);
    Router.put('/api/v1/projects/{projectId}/tasks/{taskId}', noop2);
    Router.delete('/api/v1/projects/{projectId}/tasks/{taskId}', noop2);
    Router.post('/api/v1/teams/{teamId}/members', noop1);
    Router.put('/api/v1/teams/{teamId}/members/{memberId}', noop2);
    Router.delete('/api/v1/teams/{teamId}/members/{memberId}', noop2);
    Router.put('/api/v1/orders/{orderId}', noop1);
    Router.delete('/api/v1/orders/{orderId}', noop1);

    Router.get('/health', () => Response(data: 'ok'));
    Router.get(
      '/plaintext',
      () => Response(
        data: 'Hello, World!',
        headers: const {'content-type': 'text/plain; charset=utf-8'},
      ),
    );

    Router.get(
      '/api/v1/orgs/{orgId}/users/{userId}/posts/{postId}',
      (Request req, Object orgId, Object userId, Object postId) {
        final q = req.uri.queryParameters;
        return Response.json({
          'orgId': orgId.toString(),
          'userId': userId.toString(),
          'postId': postId.toString(),
          'include': q['include'] ?? '',
          'limit': int.tryParse(q['limit'] ?? '') ?? 20,
          'sort': q['sort'] ?? 'asc',
          'requestId': req.header('x-request-id') ?? '',
          'locale': req.header('accept-language') ?? '',
        });
      },
    );

    Router.post('/api/v1/orders', (Request req) {
      final result = _processOrder(req.body);
      if (result == null) {
        return Response.json(const {'error': 'invalid_order'}, 400);
      }
      return Response.json(result);
    });

    Router.get('/api/v1/feed', (Request req) {
      final limit = int.tryParse(req.uri.queryParameters['limit'] ?? '') ?? 100;
      return Response.json(_buildFeed(limit));
    });

    Router.get('/api/v1/protected/profile', (Request req) {
      final ctx = _reqCtx(req);
      return Response.json({
        'userId': ctx['userId'],
        'role': ctx['role'],
        'requestId': ctx['requestId'],
        'authenticated': true,
      });
    }).middleware([
      _RequestIdMiddleware(),
      _CorsMiddleware(),
      _AuthMiddleware(),
      _TimingMiddleware(),
    ]);
  }
}

Future<void> main() async {
  final port = Platform.environment['PORT'] ?? '8081';
  final host =
      Platform.environment['HOST'] ?? InternetAddress.loopbackIPv4.address;

  Env().env['APP_KEY'] ??=
      Platform.environment['APP_KEY'] ?? 'dartmark-vania-benchmark-app-key32';
  Env().env['APP_ISOLATES'] = '1';

  await Application().initialize(
    config: <String, dynamic>{
      'providers': <ServiceProvider>[const _RouteServiceProvider()],
    },
    args: <String>['--host', host, '--port', port],
  );
}
