import 'dart:async';

import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_controller.dart';
import 'package:cibermax_movil/features/products/data/repositories/api_storefront_repository.dart';
import 'package:cibermax_movil/features/products/domain/catalog_models.dart';
import 'package:cibermax_movil/features/products/presentation/providers/storefront_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/customer_api_fixtures.dart';
import 'storefront_api_test.dart' show base, rawProduct, response;

void main() {
  testWidgets(
    'typing is debounced and late listing and suggestion responses are ignored',
    (tester) async {
      final requests = <http.Request>[];
      final pending = <String, Completer<http.Response>>{};
      final client = MockClient((r) {
        requests.add(r);
        final key =
            '${r.url.pathSegments.last}:${r.url.queryParameters['buscar'] ?? r.url.queryParameters['q']}';
        return (pending[key] = Completer<http.Response>()).future;
      });
      final auth = AuthController(storage: MemorySessionStorage());
      final store = StorefrontController(
        ApiStorefrontRepository(base: base, client: client),
        auth,
      );
      final catalog = CatalogSessionController(store, const ProductQuery());
      catalog.search('h');
      await tester.pump(const Duration(milliseconds: 200));
      catalog.search('hp');
      await tester.pump(const Duration(milliseconds: 349));
      expect(requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(requests, hasLength(2));
      catalog.search('epson');
      await tester.pump(const Duration(milliseconds: 350));
      pending['productos:epson']!.complete(
        response({
          'data': [rawProduct(id: 8)],
          'meta': {'total': 1},
        }),
      );
      pending['sugerencias:epson']!.complete(
        response({
          'data': {
            'populares': ['epson'],
          },
        }),
      );
      await tester.pump();
      pending['productos:hp']!.complete(
        response({
          'data': [rawProduct(id: 7)],
        }),
      );
      pending['sugerencias:hp']!.complete(
        response({
          'data': {
            'populares': ['hp'],
          },
        }),
      );
      await tester.pump();
      expect(catalog.products.single.id, '8');
      expect(catalog.suggestions.popular, ['epson']);
      expect(catalog.query.search, 'epson');
      catalog.dispose();
      store.dispose();
      auth.dispose();
      client.close();
    },
  );

  test('load more deduplicates products and retries a failed page with the same filter', () async {
    var secondCalls = 0;
    final client = MockClient((r) async {
      expect(r.url.queryParameters['id_categoria'], '91');
      if (r.url.queryParameters['page'] == '2') {
        if (++secondCalls == 1) {
          return response({'message': 'Reintenta'}, status: 500);
        }
        return response({
          'data': [rawProduct(), rawProduct(id: 8)],
          'meta': {'total': 2},
        });
      }
      return response({
        'data': [rawProduct()],
        'meta': {'total': 2},
        'links': {'next': '?page=2'},
      });
    });
    final auth = AuthController(storage: MemorySessionStorage());
    final store = StorefrontController(
      ApiStorefrontRepository(base: base, client: client),
      auth,
    );
    final catalog = CatalogSessionController(
      store,
      const ProductQuery(categoryId: '91'),
    );
    addTearDown(() {
      catalog.dispose();
      store.dispose();
      auth.dispose();
      client.close();
    });
    await catalog.refresh();
    await catalog.loadMore();
    expect(catalog.products, hasLength(1));
    expect(catalog.error?.message, 'Reintenta');
    await catalog.retry();
    expect(catalog.products.map((p) => p.id), ['7', '8']);
    expect(catalog.error, isNull);
    expect(catalog.next, isNull);
  });

  test('sign out clears private results and discards outstanding private responses', () async {
    final harness = await CustomerHarness.create();
    final pending = Completer<http.Response>();
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/inicio')) return response({'data': {}});
      if (r.headers['Authorization'] != null) return pending.future;
      return response({
        'data': [rawProduct(id: 8)],
      });
    });
    final store = StorefrontController(
      ApiStorefrontRepository(base: base, client: client),
      harness.auth,
    );
    final catalog = CatalogSessionController(store, const ProductQuery());
    addTearDown(() {
      catalog.dispose();
      store.dispose();
      client.close();
      harness.dispose();
    });
    final old = catalog.refresh();
    await harness.auth.signOut();
    await Future<void>.delayed(Duration.zero);
    expect(catalog.products.single.id, '8');
    pending.complete(
      response({
        'data': [rawProduct(id: 7)],
      }),
    );
    await old;
    expect(catalog.products.single.id, '8');
    expect(store.token, isNull);
  });

  test(
    '401 invalidates the verified session and reloads catalog as guest',
    () async {
      final harness = await CustomerHarness.create();
      final client = MockClient((r) async {
        if (r.url.path.endsWith('/inicio')) return response({'data': {}});
        if (r.headers['Authorization'] != null) {
          return response({'message': 'No autenticado.'}, status: 401);
        }
        return response({
          'data': [rawProduct(id: 8)],
        });
      });
      final store = StorefrontController(
        ApiStorefrontRepository(base: base, client: client),
        harness.auth,
      );
      final catalog = CatalogSessionController(store, const ProductQuery());
      addTearDown(() {
        catalog.dispose();
        store.dispose();
        client.close();
        harness.dispose();
      });
      await catalog.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(harness.auth.isSignedIn, false);
      expect(catalog.products.single.id, '8');
    },
  );

  test('429 prevents immediate repeated calls to the API', () async {
    var count = 0;
    final client = MockClient((r) async {
      count++;
      return response(
        {'message': 'Espera'},
        status: 429,
        headers: {'retry-after': '30'},
      );
    });
    final auth = AuthController(storage: MemorySessionStorage());
    final store = StorefrontController(
      ApiStorefrontRepository(base: base, client: client),
      auth,
    );
    final catalog = CatalogSessionController(store, const ProductQuery());
    addTearDown(() {
      catalog.dispose();
      store.dispose();
      auth.dispose();
      client.close();
    });
    await catalog.refresh();
    await catalog.refresh();
    expect(count, 1);
    expect(catalog.error?.status, 429);
  });
}
