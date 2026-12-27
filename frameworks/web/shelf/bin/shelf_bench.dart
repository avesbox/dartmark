import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart';

typedef _RouteHandler = Future<Response> Function(
  Request request,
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

class _ShelfRouter {
  final Map<String, _RouteHandler> _staticRoutes = {};
  final Map<String, List<_PatternRoute>> _paramRoutes = {};

  void add(String method, String pattern, _RouteHandler handler) {
    if (pattern.contains(':')) {
      (_paramRoutes[method] ??= []).add(_PatternRoute(method, pattern, handler));
    } else {
      _staticRoutes['$method $pattern'] = handler;
    }
  }

  Future<Response> call(Request request) async {
    final path = '/${request.url.path}';
    final staticHandler = _staticRoutes['${request.method} $path'];
    if (staticHandler != null) {
      return staticHandler(request, const <String, String>{});
    }
    final candidates = _paramRoutes[request.method];
    if (candidates != null) {
      final incoming = _splitPath(path);
      for (final route in candidates) {
        final params = route.match(incoming);
        if (params != null) {
          return route.handler(request, params);
        }
      }
    }
    return _json(404, const {'error': 'not_found'});
  }
}

Response _json(int status, Object data, [Map<String, Object>? headers]) =>
    Response(
      status,
      body: jsonEncode(data),
      headers: {'content-type': 'application/json', ...?headers},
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

Middleware _requestIdMiddleware() => (Handler inner) => (Request req) async {
      final requestId = req.headers['x-request-id'] ?? 'generated';
      final response =
          await inner(req.change(context: {'requestId': requestId}));
      return response.change(headers: {'x-request-id': requestId});
    };

Middleware _corsMiddleware() => (Handler inner) => (Request req) async {
      final origin = req.headers['origin'] ?? '*';
      final response = await inner(req);
      return response.change(
        headers: {'access-control-allow-origin': origin, 'vary': 'Origin'},
      );
    };

Middleware _authMiddleware() => (Handler inner) => (Request req) async {
      if (req.headers['authorization'] != 'Bearer bench-secret-token') {
        return _json(401, const {'error': 'unauthorized'});
      }
      return inner(req.change(context: {'userId': 'usr-100', 'role': 'admin'}));
    };

Middleware _timingMiddleware() => (Handler inner) => (Request req) async {
      final sw = Stopwatch()..start();
      final response = await inner(req);
      sw.stop();
      return response.change(
        headers: {'x-response-time-us': '${sw.elapsedMicroseconds}'},
      );
    };

Future<void> main(List<String> args) async {
  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final host =
      Platform.environment['HOST'] ?? InternetAddress.loopbackIPv4.address;

  final router = _ShelfRouter();

  Future<Response> noop(Request req, Map<String, String> params) async =>
      _json(200, const {'ok': true});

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

  router.add('GET', '/health', (req, _) async => Response.ok('ok'));
  router.add(
    'GET',
    '/plaintext',
    (req, _) async => Response.ok(
      'Hello, World!',
      headers: const {'content-type': 'text/plain; charset=utf-8'},
    ),
  );

  router.add('GET', '/api/v1/orgs/:orgId/users/:userId/posts/:postId',
      (req, params) async {
    final q = req.url.queryParameters;
    return _json(200, {
      'orgId': params['orgId'] ?? '',
      'userId': params['userId'] ?? '',
      'postId': params['postId'] ?? '',
      'include': q['include'] ?? '',
      'limit': int.tryParse(q['limit'] ?? '') ?? 20,
      'sort': q['sort'] ?? 'asc',
      'requestId': req.headers['x-request-id'] ?? '',
      'locale': req.headers['accept-language'] ?? '',
    });
  });

  router.add('POST', '/api/v1/orders', (req, _) async {
    final raw = await req.readAsString();
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
    final result = _processOrder(decoded);
    if (result == null) {
      return _json(400, const {'error': 'invalid_order'});
    }
    return _json(200, result);
  });

  router.add('GET', '/api/v1/feed', (req, _) async {
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '') ?? 100;
    return _json(200, _buildFeed(limit));
  });

  final protectedHandler = const Pipeline()
      .addMiddleware(_requestIdMiddleware())
      .addMiddleware(_corsMiddleware())
      .addMiddleware(_authMiddleware())
      .addMiddleware(_timingMiddleware())
      .addHandler((Request req) {
    return _json(200, {
      'userId': req.context['userId'],
      'role': req.context['role'],
      'requestId': req.context['requestId'],
      'authenticated': true,
    });
  });

  router.add(
    'GET',
    '/api/v1/protected/profile',
    (req, _) async => await protectedHandler(req),
  );

  final server = await serve(router.call, host, port);
  print('Serving at http://${server.address.host}:${server.port}');
}
