import 'dart:async';

import 'package:serinus/serinus.dart';

final _requestIdKey = ContextKey<String>('requestId');
final _userIdKey = ContextKey<String>('userId');
final _roleKey = ContextKey<String>('role');

Map<String, Object?>? _processOrder(Object? decoded) {
  if (decoded is! Map) {
    return null;
  }
  final orderId = decoded['orderId'];
  final currency = decoded['currency'];
  final customer = decoded['customer'];
  final items = decoded['items'];
  if (orderId is! String || orderId.isEmpty) {
    return null;
  }
  if (currency is! String || currency.isEmpty) {
    return null;
  }
  if (customer is! Map) {
    return null;
  }
  final customerId = customer['id'];
  final email = customer['email'];
  if (customerId is! String || customerId.isEmpty) {
    return null;
  }
  if (email is! String || !email.contains('@')) {
    return null;
  }
  if (items is! List || items.isEmpty) {
    return null;
  }

  var itemCount = 0;
  var subtotalCents = 0;
  for (final rawItem in items) {
    if (rawItem is! Map) {
      return null;
    }
    final qty = rawItem['quantity'];
    final price = rawItem['unitPriceCents'];
    if (qty is! num || qty <= 0) {
      return null;
    }
    if (price is! num || price < 0) {
      return null;
    }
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

FutureOr<Response> _requestIdMiddleware(
  RequestContext<Object?> ctx,
  Next next,
) {
  final requestId = ctx.header('x-request-id') ?? 'generated';
  ctx.set(_requestIdKey, requestId);
  ctx.res.header('x-request-id', requestId);
  return next(ctx);
}

FutureOr<Response> _corsMiddleware(
  RequestContext<Object?> ctx,
  Next next,
) {
  final origin = ctx.header('origin') ?? '*';
  ctx.res.header('access-control-allow-origin', origin);
  ctx.res.vary('Origin');
  return next(ctx);
}

FutureOr<Response> _authMiddleware(
  RequestContext<Object?> ctx,
  Next next,
) {
  if (ctx.header('authorization') != 'Bearer bench-secret-token') {
    return Response.json(
      const {'error': 'unauthorized'},
      status: StatusCode.unauthorized,
    );
  }
  ctx.set(_userIdKey, 'usr-100');
  ctx.set(_roleKey, 'admin');
  return next(ctx);
}

FutureOr<Response> _timingMiddleware(
  RequestContext<Object?> ctx,
  Next next,
) {
  final sw = Stopwatch()..start();
  final result = next(ctx);
  if (result is Future<Response>) {
    return result.then((response) {
      sw.stop();
      return response.withHeader(
        'x-response-time-us',
        '${sw.elapsedMicroseconds}',
      );
    });
  }
  sw.stop();
  return result.withHeader('x-response-time-us', '${sw.elapsedMicroseconds}');
}

class AppController extends Controller {
  AppController() : super('/') {
    Map<String, Object?> noop(HttpContext ctx) => const {'ok': true};

    for (var i = 0; i < 20; i++) {
      get('/api/v1/static/r${i.toString().padLeft(2, '0')}', noop);
    }
    for (var i = 0; i < 10; i++) {
      post<Object?, Map<String, Object?>>(
        '/api/v1/static/p${i.toString().padLeft(2, '0')}',
        noop,
        status: StatusCode.ok,
      );
    }
    get('/api/v1/projects/:projectId/tasks/:taskId', noop);
    get('/api/v1/teams/:teamId/members/:memberId', noop);
    get('/api/v1/accounts/:accountId/invoices/:invoiceId', noop);
    get('/api/v1/workspaces/:workspaceId/channels/:channelId', noop);
    get('/api/v1/stores/:storeId/products/:productId', noop);
    get('/api/v1/clusters/:clusterId/nodes/:nodeId', noop);
    get('/api/v1/repos/:owner/:repo/issues/:issueId', noop);
    get('/api/v1/regions/:region/zones/:zone/instances/:instanceId', noop);
    get('/api/v1/tenants/:tenantId/audit/:eventId', noop);
    get('/api/v1/catalog/:category/items/:itemId', noop);
    post<Object?, Map<String, Object?>>(
      '/api/v1/projects/:projectId/tasks',
      noop,
      status: StatusCode.ok,
    );
    on<Object?, Map<String, Object?>>(
      Route.put('/api/v1/projects/:projectId/tasks/:taskId'),
      noop,
    );
    on<Object?, Map<String, Object?>>(
      Route.delete('/api/v1/projects/:projectId/tasks/:taskId'),
      noop,
    );
    post<Object?, Map<String, Object?>>(
      '/api/v1/teams/:teamId/members',
      noop,
      status: StatusCode.ok,
    );
    on<Object?, Map<String, Object?>>(
      Route.put('/api/v1/teams/:teamId/members/:memberId'),
      noop,
    );
    on<Object?, Map<String, Object?>>(
      Route.delete('/api/v1/teams/:teamId/members/:memberId'),
      noop,
    );
    on<Object?, Map<String, Object?>>(
      Route.put('/api/v1/orders/:orderId'),
      noop,
    );
    on<Object?, Map<String, Object?>>(
      Route.delete('/api/v1/orders/:orderId'),
      noop,
    );

    onStatic(Route.get('/health'), 'ok');
    get('/plaintext', (ctx) => 'Hello, World!');

    get('/api/v1/orgs/:orgId/users/:userId/posts/:postId', _routing);
    post<Map<String, dynamic>, Object>(
      '/api/v1/orders',
      _createOrder,
      status: StatusCode.ok,
    );
    get('/api/v1/feed', _feed);
    get(
      '/api/v1/protected/profile',
      _profile,
      middlewares: const [
        _requestIdMiddleware,
        _corsMiddleware,
        _authMiddleware,
        _timingMiddleware,
      ],
    );
  }

  Map<String, Object?> _routing(HttpContext ctx) {
    final q = ctx.request.query;
    return {
      'orgId': ctx.params['orgId'] ?? '',
      'userId': ctx.params['userId'] ?? '',
      'postId': ctx.params['postId'] ?? '',
      'include': q['include'] ?? '',
      'limit': int.tryParse(q['limit'] ?? '') ?? 20,
      'sort': q['sort'] ?? 'asc',
      'requestId': ctx.header('x-request-id') ?? '',
      'locale': ctx.header('accept-language') ?? '',
    };
  }

  Object _createOrder(RequestContext<Map<String, dynamic>> ctx) {
    final result = _processOrder(ctx.body);
    if (result == null) {
      return Response.json(
        const {'error': 'invalid_order'},
        status: StatusCode.badRequest,
      );
    }
    return result;
  }

  Map<String, Object?> _feed(HttpContext ctx) {
    final limit = int.tryParse(ctx.request.query['limit'] ?? '') ?? 100;
    return _buildFeed(limit);
  }

  Map<String, Object?> _profile(HttpContext ctx) {
    return {
      'userId': ctx.require(_userIdKey),
      'role': ctx.require(_roleKey),
      'requestId': ctx.require(_requestIdKey),
      'authenticated': true,
    };
  }
}
