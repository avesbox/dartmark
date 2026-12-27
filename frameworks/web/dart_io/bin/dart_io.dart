import 'dart:convert';
import 'dart:io';

typedef _RouteHandler = Future<void> Function(
  HttpRequest request,
  Map<String, String> params,
);

class _PatternRoute {
  final String method;
  final List<String> segments;
  final _RouteHandler handler;

  _PatternRoute(this.method, String pattern, this.handler)
      : segments = _splitPath(pattern);

  Map<String, String>? match(List<String> incoming) {
    if (incoming.length != segments.length) return null;
    Map<String, String>? params;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.startsWith(':')) {
        (params ??= <String, String>{})[seg.substring(1)] = incoming[i];
      } else if (seg != incoming[i]) {
        return null;
      }
    }
    return params ?? const <String, String>{};
  }
}

List<String> _splitPath(String path) =>
    path.split('/').where((s) => s.isNotEmpty).toList(growable: false);

class _Router {
  final Map<String, _RouteHandler> _staticRoutes = {};
  final Map<String, List<_PatternRoute>> _paramRoutes = {};

  void add(String method, String pattern, _RouteHandler handler) {
    if (pattern.contains(':')) {
      (_paramRoutes[method] ??= []).add(_PatternRoute(method, pattern, handler));
    } else {
      _staticRoutes['$method $pattern'] = handler;
    }
  }

  Future<void> dispatch(HttpRequest request) async {
    final path = request.uri.path;
    final staticHandler = _staticRoutes['${request.method} $path'];
    if (staticHandler != null) {
      await staticHandler(request, const <String, String>{});
      return;
    }
    final candidates = _paramRoutes[request.method];
    if (candidates != null) {
      final incoming = _splitPath(path);
      for (final route in candidates) {
        final params = route.match(incoming);
        if (params != null) {
          await route.handler(request, params);
          return;
        }
      }
    }
    _sendJson(request.response, HttpStatus.notFound, const {'error': 'not_found'});
  }
}

Future<void> _sendText(HttpResponse res, int status, String body) async {
  res
    ..statusCode = status
    ..headers.contentType = ContentType.text
    ..write(body);
  await res.close();
}

Future<void> _sendJson(HttpResponse res, int status, Object data) async {
  res
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(data));
  await res.close();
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

typedef _PipelineFn = Future<void> Function(
  HttpRequest request,
  Map<String, Object?> context,
);

_PipelineFn _withRequestId(_PipelineFn next) => (req, ctx) async {
      final requestId = req.headers.value('x-request-id') ?? 'generated';
      ctx['requestId'] = requestId;
      req.response.headers.set('x-request-id', requestId);
      await next(req, ctx);
    };

_PipelineFn _withCors(_PipelineFn next) => (req, ctx) async {
      final origin = req.headers.value('origin') ?? '*';
      req.response.headers.set('access-control-allow-origin', origin);
      req.response.headers.set('vary', 'Origin');
      await next(req, ctx);
    };

_PipelineFn _withAuth(_PipelineFn next) => (req, ctx) async {
      if (req.headers.value('authorization') != 'Bearer bench-secret-token') {
        await _sendJson(
          req.response,
          HttpStatus.unauthorized,
          const {'error': 'unauthorized'},
        );
        return;
      }
      ctx['userId'] = 'usr-100';
      ctx['role'] = 'admin';
      await next(req, ctx);
    };

_PipelineFn _withTiming(_PipelineFn next) => (req, ctx) async {
      final sw = Stopwatch()..start();
      await next(req, ctx);
      sw.stop();
    };

Future<void> main(List<String> args) async {
  final port = int.parse(Platform.environment['PORT'] ?? '8081');
  final router = _Router();

  Future<void> noop(HttpRequest req, Map<String, String> params) =>
      _sendJson(req.response, HttpStatus.ok, const {'ok': true});

  // 48 decoy routes to exercise a realistic 50+ route table.
  for (var i = 0; i < 20; i++) {
    router.add('GET', '/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
  }
  for (var i = 0; i < 10; i++) {
    router.add('POST', '/api/v1/static/p${i.toString().padLeft(2, '0')}', noop);
  }
  for (final route in const [
    ('GET', '/api/v1/projects/:projectId/tasks/:taskId'),
    ('GET', '/api/v1/teams/:teamId/members/:memberId'),
    ('GET', '/api/v1/accounts/:accountId/invoices/:invoiceId'),
    ('GET', '/api/v1/workspaces/:workspaceId/channels/:channelId'),
    ('GET', '/api/v1/stores/:storeId/products/:productId'),
    ('GET', '/api/v1/clusters/:clusterId/nodes/:nodeId'),
    ('GET', '/api/v1/repos/:owner/:repo/issues/:issueId'),
    ('GET', '/api/v1/regions/:region/zones/:zone/instances/:instanceId'),
    ('GET', '/api/v1/tenants/:tenantId/audit/:eventId'),
    ('GET', '/api/v1/catalog/:category/items/:itemId'),
    ('POST', '/api/v1/projects/:projectId/tasks'),
    ('PUT', '/api/v1/projects/:projectId/tasks/:taskId'),
    ('DELETE', '/api/v1/projects/:projectId/tasks/:taskId'),
    ('POST', '/api/v1/teams/:teamId/members'),
    ('PUT', '/api/v1/teams/:teamId/members/:memberId'),
    ('DELETE', '/api/v1/teams/:teamId/members/:memberId'),
    ('PUT', '/api/v1/orders/:orderId'),
    ('DELETE', '/api/v1/orders/:orderId'),
  ]) {
    router.add(route.$1, route.$2, noop);
  }

  router.add('GET', '/health', (req, _) => _sendText(req.response, 200, 'ok'));
  router.add(
    'GET',
    '/plaintext',
    (req, _) => _sendText(req.response, 200, 'Hello, World!'),
  );

  router.add('GET', '/api/v1/orgs/:orgId/users/:userId/posts/:postId',
      (req, params) async {
    final q = req.uri.queryParameters;
    await _sendJson(req.response, HttpStatus.ok, {
      'orgId': params['orgId'] ?? '',
      'userId': params['userId'] ?? '',
      'postId': params['postId'] ?? '',
      'include': q['include'] ?? '',
      'limit': int.tryParse(q['limit'] ?? '') ?? 20,
      'sort': q['sort'] ?? 'asc',
      'requestId': req.headers.value('x-request-id') ?? '',
      'locale': req.headers.value('accept-language') ?? '',
    });
  });

  router.add('POST', '/api/v1/orders', (req, _) async {
    final raw = await utf8.decoder.bind(req).join();
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
    final result = _processOrder(decoded);
    if (result == null) {
      await _sendJson(
        req.response,
        HttpStatus.badRequest,
        const {'error': 'invalid_order'},
      );
      return;
    }
    await _sendJson(req.response, HttpStatus.ok, result);
  });

  router.add('GET', '/api/v1/feed', (req, _) async {
    final limit = int.tryParse(req.uri.queryParameters['limit'] ?? '') ?? 100;
    await _sendJson(req.response, HttpStatus.ok, _buildFeed(limit));
  });

  final protectedPipeline = _withRequestId(
    _withCors(
      _withAuth(
        _withTiming((req, ctx) async {
          final sw = Stopwatch()..start();
          final payload = jsonEncode({
            'userId': ctx['userId'],
            'role': ctx['role'],
            'requestId': ctx['requestId'],
            'authenticated': true,
          });
          sw.stop();
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..headers.set('x-response-time-us', '${sw.elapsedMicroseconds}')
            ..write(payload);
          await req.response.close();
        }),
      ),
    ),
  );

  router.add(
    'GET',
    '/api/v1/protected/profile',
    (req, _) => protectedPipeline(req, <String, Object?>{}),
  );

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  print('listening on $port');

  server.listen(router.dispatch);
}
