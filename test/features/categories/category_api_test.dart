import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/test_catalog_app.dart';

import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/categories/domain/entities/category_catalog.dart';
import 'package:cibermax_movil/features/categories/domain/repositories/remote_category_repository.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';

import '../../support/demo_product_repository.dart';

final apiFixture = File('test/fixtures/categories_api.json').readAsStringSync();
http.Response response(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ShopController controller(RemoteCategoryRepository source) => ShopController(
  const DemoProductRepository(),
  categoriesRepository: const DemoCategoryRepository(),
  remoteCategories: source,
  productSubcategorySlugs: const {
    'multifuncionales': 'impresoras',
    'impresoras-wifi': 'impresoras',
  },
);

class PendingCategories implements RemoteCategoryRepository {
  final requests = <Completer<CategoryCatalog>>[];
  @override
  Future<CategoryCatalog> fetchCategories() {
    final request = Completer<CategoryCatalog>();
    requests.add(request);
    return request.future;
  }
}

Future<void> selectFilter(WidgetTester tester, String prefix, String id) async {
  final filter = find.byKey(ValueKey('$prefix-$id'));
  await Scrollable.ensureVisible(tester.element(filter), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(filter);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'real API schema preserves numeric IDs, accented names and nested parents',
    () async {
      final client = MockClient((request) async {
        expect(
          request.url.path,
          Uri.parse(ApiCategoryRepository.defaultEndpoint).path,
        );
        expect(request.url.queryParameters['arbol'], '1');
        expect(request.url.queryParameters['por_pagina'], '100');
        expect(request.headers['Accept'], 'application/json');
        return http.Response(apiFixture, 200);
      });
      addTearDown(client.close);
      final catalog = await ApiCategoryRepository(client: client)
          .fetchCategories();
      expect(catalog.categories.length, 8);
      expect(catalog.subcategories.length, 27);
      expect(catalog.categories.first.name, 'Cómputo');
      expect(catalog.categories.map((item) => item.id), [
        '1',
        '6',
        '13',
        '18',
        '22',
        '26',
        '29',
        '33',
      ]);
      expect(
        catalog.subcategories
            .where((item) => item.categoryId == '26')
            .map((item) => item.name),
        ['Impresoras', 'Tintas y tóneres'],
      );
      expect(catalog.categories.first.description, '');
      expect(() => catalog.categories.clear(), throwsUnsupportedError);
    },
  );

  test('follows pagination, respects order and excludes inactive parents and children', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      if (request.url.queryParameters['page'] == '2') {
        return response({
          'data': [
            {'id_categoria': 6, 'nombre': 'Componentes', 'subcategorias': []},
          ],
          'links': {'next': null},
        });
      }
      return response({
        'data': [
          {'id_categoria': 99, 'nombre': 'Oculta', 'activo': false, 'orden': 0},
          {
            'id_categoria': 1,
            'nombre': 'Cómputo',
            'orden': 1,
            'subcategorias': [
              {
                'id_categoria': 3,
                'nombre': 'Monitores',
                'orden': 2,
                'id_categoria_padre': 1,
              },
              {
                'id_categoria': 2,
                'nombre': 'Laptops',
                'orden': 1,
                'id_categoria_padre': 1,
              },
              {'id_categoria': 4, 'nombre': 'Oculta', 'activo': false},
            ],
          },
        ],
        'links': {'next': '${ApiCategoryRepository.defaultEndpoint}?page=2'},
      });
    });
    addTearDown(client.close);
    final catalog = await ApiCategoryRepository(client: client)
        .fetchCategories();
    expect(requests.length, 2);
    expect(catalog.categories.map((item) => item.id), ['1', '6']);
    expect(catalog.subcategories.map((item) => item.id), ['2', '3']);
  });

  test(
    'rejects HTTP errors, invalid JSON, duplicate IDs and unrelated children',
    () async {
      for (final result in [
        http.Response('Unavailable', 503),
        http.Response('<html>Oops</html>', 200),
        response({
          'data': [
            {'id_categoria': 1, 'nombre': 'A'},
            {'id_categoria': 1, 'nombre': 'B'},
          ],
        }),
        response({
          'data': [
            {
              'id_categoria': 1,
              'nombre': 'A',
              'subcategorias': [
                {'id_categoria': 2, 'id_categoria_padre': 99, 'nombre': 'B'},
              ],
            },
          ],
        }),
      ]) {
        final client = MockClient((_) async => result);
        addTearDown(client.close);
        await expectLater(
          ApiCategoryRepository(client: client).fetchCategories(),
          throwsA(isA<Exception>()),
        );
      }
    },
  );

  test(
    'does not follow pagination outside the endpoint or in a loop',
    () async {
      for (final next in [
        'https://example.com/categories',
        ApiCategoryRepository.defaultEndpoint,
      ]) {
        var calls = 0;
        final client = MockClient((_) async {
          calls++;
          return response({
            'data': [],
            'links': {'next': next},
          });
        });
        addTearDown(client.close);
        await expectLater(
          ApiCategoryRepository(client: client).fetchCategories(),
          throwsFormatException,
        );
        expect(calls, 1);
      }
    },
  );

  test('request has a timeout', () async {
    final pending = Completer<http.Response>();
    final client = MockClient((_) => pending.future);
    addTearDown(client.close);
    final repository = ApiCategoryRepository(
      client: client,
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(
      repository.fetchCategories(),
      throwsA(isA<TimeoutException>()),
    );
    pending.complete(response({'data': []}));
  });

  test('store coalesces requests, retains successful data on failure and allows retry', () async {
    final source = PendingCategories();
    final shop = controller(source);
    addTearDown(shop.dispose);
    final catalog = await ApiCategoryRepository(
      client: MockClient((_) async => http.Response(apiFixture, 200)),
    ).fetchCategories();
    expect(shop.categories, isEmpty);
    final load = shop.refreshCategories();
    expect(identical(load, shop.refreshCategories()), isTrue);
    expect(source.requests.length, 1);
    expect(shop.loadingCategories, isTrue);
    source.requests.first.complete(catalog);
    await load;
    expect(shop.categories.length, 8);
    expect(shop.productsForCategory('26').length, 80);
    expect(shop.productsForSubcategory('27').length, 80);
    expect(shop.productsForSubcategory('28'), isEmpty);
    final oldProducts = [...shop.products];
    final fail = shop.refreshCategories();
    source.requests[1].completeError(StateError('Offline'));
    await fail;
    expect(shop.categories.length, 8);
    expect(shop.categoriesError, isNotNull);
    final retry = shop.refreshCategories();
    source.requests[2].complete(
      CategoryCatalog(categories: [], subcategories: []),
    );
    await retry;
    expect(shop.categories, isEmpty);
    expect(shop.categoriesError, isNull);
    expect(shop.products, oldProducts);
    expect(shop.categoryFor(shop.products.first).id, 'impresoras');
  });

  test(
    'disposing while a request is pending does not notify after disposal',
    () async {
      final source = PendingCategories();
      final shop = controller(source);
      final load = shop.refreshCategories();
      shop.dispose();
      source.requests.single.complete(
        CategoryCatalog(categories: [], subcategories: []),
      );
      await load;
    },
  );

  testWidgets(
    'products use API categories, show only their children and filter existing printers',
    (tester) async {
      final client = MockClient((_) async => http.Response(apiFixture, 200));
      addTearDown(client.close);
      await tester.pumpWidget(
        TestCatalogApp(remoteCategories: ApiCategoryRepository(client: client)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
      await tester.pumpAndSettle();
      expect(find.text('Cómputo'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalog-category-impresoras')),
        findsNothing,
      );
      await selectFilter(tester, 'catalog-category', '1');
      expect(find.text('Laptops'), findsOneWidget);
      expect(find.text('PCs de escritorio'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalog-subcategory-27')),
        findsNothing,
      );
      await selectFilter(tester, 'catalog-subcategory', '2');
      expect(find.text('0 productos'), findsOneWidget);
      await selectFilter(tester, 'catalog-category', '26');
      expect(
        find.byKey(const ValueKey('catalog-subcategory-all')),
        findsOneWidget,
      );
      expect(find.text('80 productos'), findsOneWidget);
      expect(find.text('Laptops'), findsNothing);
      await selectFilter(tester, 'catalog-subcategory', '28');
      expect(find.text('0 productos'), findsOneWidget);
      await selectFilter(tester, 'catalog-subcategory', '27');
      expect(find.text('80 productos'), findsOneWidget);
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'loading, error and retry use the same screen without showing demo categories',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final client = MockClient((_) {
        calls++;
        return calls == 1
            ? pending.future
            : Future.value(http.Response(apiFixture, 200));
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        TestCatalogApp(remoteCategories: ApiCategoryRepository(client: client)),
      );
      // Advance splash frames without waiting for the pending network spinner.
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
      await tester.pump();
      expect(find.text('Cargando categorías…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalog-category-impresoras')),
        findsNothing,
      );
      pending.complete(http.Response('Unavailable', 503));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('categories-error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('categories-retry')));
      await tester.pumpAndSettle();
      expect(find.text('Cómputo'), findsOneWidget);
      expect(calls, 2);
      final shop = ShopScope.of(tester.element(find.byType(HomePage)));
      expect(shop.products.length, 80);
      expect(tester.takeException(), isNull);
    },
  );
}
