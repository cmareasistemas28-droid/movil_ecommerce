import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/products/data/repositories/api_product_repository.dart';
import 'package:cibermax_movil/features/products/data/repositories/empty_product_repository.dart';
import 'package:cibermax_movil/features/products/domain/entities/product.dart';
import 'package:cibermax_movil/features/products/domain/repositories/remote_product_repository.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_card.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_image.dart';

String fixturePage(int page) =>
    File('test/fixtures/products_api_page_$page.json').readAsStringSync();
String categoriesFixture() =>
    File('test/fixtures/categories_api.json').readAsStringSync();
http.Response jsonResponse(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
http.Response fixtureResponse(Uri uri) => http.Response(
  uri.path.endsWith('/categorias')
      ? categoriesFixture()
      : uri.queryParameters['id_categoria'] != null
      ? File(
          'test/fixtures/products_api_category_${uri.queryParameters['id_categoria']}.json',
        ).readAsStringSync()
      : fixturePage(int.parse(uri.queryParameters['page'] ?? '1')),
  200,
);

class PendingProducts implements RemoteProductRepository {
  final requests = <Completer<List<Product>>>[];
  @override
  Future<List<Product>> fetchProducts({List<String> categoryIds = const []}) {
    final request = Completer<List<Product>>();
    requests.add(request);
    return request.future;
  }
}

ShopController store(RemoteProductRepository products, http.Client client) =>
    ShopController(
      const EmptyProductRepository(),
      categoriesRepository: const DemoCategoryRepository(),
      remoteCategories: ApiCategoryRepository(client: client),
      remoteProducts: products,
    );

Future<void> selectFilter(WidgetTester tester, String prefix, String id) async {
  final filter = find.byKey(ValueKey('$prefix-$id'));
  await Scrollable.ensureVisible(tester.element(filter), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(filter);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'pagination preserves the category filter when next links omit it',
    () async {
      final rows =
          (jsonDecode(
                File('test/fixtures/products_api_category_1.json')
                    .readAsStringSync(),
              )['data']
              as List);
      final client = MockClient((request) async {
        expect(request.url.queryParameters['id_categoria'], '1');
        final last = request.url.queryParameters['page'] == '2';
        return jsonResponse({
          'data': last ? rows.sublist(5) : rows.sublist(0, 5),
          'links': {
            'next': last
                ? null
                : '${ApiProductRepository.defaultEndpoint}?page=2',
          },
        });
      });
      addTearDown(client.close);
      expect(
        (await ApiProductRepository(client: client)
                .fetchProducts(categoryIds: ['1']))
            .length,
        10,
      );
    },
  );
  test(
    'loads all API categories without the duplicated global-page IDs',
    () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return fixtureResponse(request.url);
      });
      addTearDown(client.close);
      final products = await ApiProductRepository(client: client).fetchProducts(
        categoryIds: ['1', '6', '13', '18', '22', '26', '29', '33'],
      );
      expect(calls, 8);
      expect(products.length, 61);
      expect(products.map((item) => item.id).toSet().length, 61);
      expect(products.map((item) => item.subcategoryId).toSet().length, 27);
      final printer = products.singleWhere((item) => item.id == '48');
      expect(printer.subcategoryId, '27');
      expect(printer.priceCents, 69900);
      expect(printer.oldPriceCents, 74900);
      expect(printer.stock, 9);
      expect(printer.specifications['Marca'], 'Epson');
      expect(printer.specifications['Garantía'], '12 meses');
      expect(printer.rating, 0);
      expect(printer.primaryImage, isNull);
      expect(printer.isFeatured, isTrue);
      expect(printer.createdAt!.isUtc, isTrue);
      expect(products.where((item) => item.oldPriceCents != null).length, 8);
      expect(() => products.clear(), throwsUnsupportedError);
    },
  );

  test('uses final prices once, parses decimal strings exactly and accepts zero stock', () async {
    final row = Map<String, dynamic>.from(
      (jsonDecode(fixturePage(1))['data'] as List).first as Map,
    );
    row.addAll({
      'precio_venta_con_igv': '1.30',
      'precio_final': '0.29',
      'stock_libre': '0',
      'imagen_principal': '/storage/products/item.jpg',
    });
    final client = MockClient(
      (_) async => jsonResponse({
        'data': [row],
      }),
    );
    addTearDown(client.close);
    final product = (await ApiProductRepository(
      client: client,
    ).fetchProducts()).single;
    expect(product.priceCents, 29);
    expect(product.oldPriceCents, 130);
    expect(product.stock, 0);
    expect(
      product.primaryImage,
      'https://ecomers-ciber-max-laravel.onrender.com/storage/products/item.jpg',
    );
  });

  test('filters inactive products and does not publish incomplete or invalid pages', () async {
    final row = Map<String, dynamic>.from(
      (jsonDecode(fixturePage(1))['data'] as List).first as Map,
    );
    final inactive = {...row, 'activo': false};
    final client = MockClient(
      (_) async => jsonResponse({
        'data': [inactive],
      }),
    );
    addTearDown(client.close);
    expect(await ApiProductRepository(client: client).fetchProducts(), isEmpty);
    for (final invalid in [
      {...row, 'precio_final': -1},
      {...row, 'stock_libre': -2},
      {...row, 'id_categoria': 999},
      {...row, 'codigo_moneda': 'USD'},
    ]) {
      final badClient = MockClient(
        (_) async => jsonResponse({
          'data': [invalid],
        }),
      );
      addTearDown(badClient.close);
      await expectLater(
        ApiProductRepository(client: badClient).fetchProducts(),
        throwsFormatException,
      );
    }
    final brokenPage = MockClient(
      (request) async => request.url.queryParameters['page'] == '2'
          ? http.Response('Unavailable', 503)
          : fixtureResponse(request.url),
    );
    addTearDown(brokenPage.close);
    await expectLater(
      ApiProductRepository(client: brokenPage).fetchProducts(),
      throwsA(isA<http.ClientException>()),
    );
  });

  test(
    'rejects repeated pages, external links and duplicate product IDs',
    () async {
      final row = (jsonDecode(fixturePage(1))['data'] as List).first;
      for (final body in [
        {
          'data': [row, row],
        },
        {
          'data': [],
          'links': {'next': ApiProductRepository.defaultEndpoint},
        },
        {
          'data': [],
          'links': {'next': 'https://example.com/productos'},
        },
      ]) {
        final client = MockClient((_) async => jsonResponse(body));
        addTearDown(client.close);
        await expectLater(
          ApiProductRepository(client: client).fetchProducts(),
          throwsFormatException,
        );
      }
    },
  );

  test('store waits for categories, filters every subcategory and preserves data on error', () async {
    final client = MockClient((request) async => fixtureResponse(request.url));
    addTearDown(client.close);
    final products = await ApiProductRepository(client: client).fetchProducts(
      categoryIds: ['1', '6', '13', '18', '22', '26', '29', '33'],
    );
    final pending = PendingProducts();
    final shop = store(pending, client);
    addTearDown(shop.dispose);
    final first = shop.refreshProducts();
    expect(identical(first, shop.refreshProducts()), isTrue);
    expect(shop.loadingCategories, isTrue);
    expect(pending.requests, isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(pending.requests.length, 1);
    pending.requests.first.complete(products);
    await first;
    expect(shop.products.length, 61);
    var total = 0;
    for (final subcategory in shop.subcategories) {
      final selected = shop.productsForSubcategory(subcategory.id);
      expect(selected, isNotEmpty);
      expect(
        selected.every((item) => item.subcategoryId == subcategory.id),
        isTrue,
      );
      expect(
        selected.every(
          (item) => shop.categoryFor(item).id == subcategory.categoryId,
        ),
        isTrue,
      );
      total += selected.length;
    }
    expect(total, 61);
    expect(shop.productsForCategory('26').length, 4);
    final refresh = shop.refreshProducts();
    await Future<void>.delayed(Duration.zero);
    pending.requests[1].completeError(StateError('Offline'));
    await refresh;
    expect(shop.products.length, 61);
    expect(shop.productsError, isNotNull);
    final retry = shop.refreshProducts();
    await Future<void>.delayed(Duration.zero);
    pending.requests[2].complete(products);
    await retry;
    expect(shop.productsError, isNull);
  });

  test('catalog refresh reconciles cart price and stock, without changing order snapshots', () async {
    var changed = false;
    final row = Map<String, dynamic>.from(
      (jsonDecode(fixturePage(1))['data'] as List).first as Map,
    );
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/categorias')) {
        return fixtureResponse(request.url);
      }
      if (request.url.queryParameters['id_categoria'] != '29') {
        return jsonResponse({'data': []});
      }
      return jsonResponse({
        'data': [
          {
            ...row,
            'stock_libre': changed ? 2 : 15,
            'precio_final': changed ? 89 : 99,
          },
        ],
      });
    });
    addTearDown(client.close);
    final shop = store(ApiProductRepository(client: client), client);
    addTearDown(shop.dispose);
    await shop.refreshProducts();
    shop.add(shop.products.single, 5);
    changed = true;
    await shop.refreshProducts();
    expect(shop.items.single.quantity, 2);
    expect(shop.items.single.product.priceCents, 8900);
    await shop.saveAddress(
      department: 'Junín',
      province: 'Huancayo',
      district: 'El Tambo',
      street: 'Calle 123',
    );
    final order = await shop.placeOrder();
    changed = false;
    await shop.refreshProducts();
    expect(order.lines.single.unitPriceCents, 8900);
  });

  testWidgets(
    'API subcategory lists its products from all pages and opens detail/cart',
    (tester) async {
      final client = MockClient(
        (request) async => fixtureResponse(request.url),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(
          remoteCategories: ApiCategoryRepository(client: client),
          remoteProducts: ApiProductRepository(client: client),
        ),
      );
      await tester.pumpAndSettle();
      final shop = ShopScope.of(tester.element(find.byType(HomePage)));
      expect(shop.products.length, 61);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
      await tester.pumpAndSettle();
      expect(find.text('61 productos'), findsOneWidget);
      await selectFilter(tester, 'catalog-category', '1');
      await selectFilter(tester, 'catalog-subcategory', '2');
      expect(find.text('3 productos'), findsOneWidget);
      expect(
        tester
            .widgetList<ProductCard>(find.byType(ProductCard))
            .every((card) => card.product.subcategoryId == '2'),
        isTrue,
      );
      final product = shop.productsForSubcategory('2').first;
      final name = find.text(product.name);
      await Scrollable.ensureVisible(tester.element(name), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(find.byType(ProductImage), findsOneWidget);
      expect(find.text('Sin reseñas'), findsOneWidget);
      await tester.tap(find.byKey(const Key('detail-add')));
      await tester.pumpAndSettle();
      expect(shop.cartCount, 1);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Carrito'));
      await tester.pumpAndSettle();
      expect(find.text(product.name), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'products show loading and support retry without changing the chosen subcategory',
    (tester) async {
      var calls = 0;
      final pending = Completer<http.Response>();
      final client = MockClient((request) {
        if (request.url.path.endsWith('/categorias')) {
          return Future.value(fixtureResponse(request.url));
        }
        calls++;
        return calls == 1
            ? pending.future
            : Future.value(fixtureResponse(request.url));
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(
          remoteCategories: ApiCategoryRepository(client: client),
          remoteProducts: ApiProductRepository(client: client),
        ),
      );
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
      await tester.pump();
      expect(find.text('Cargando productos…'), findsOneWidget);
      // Filters remain usable while the first product request is pending.
      final category = find.byKey(const ValueKey('catalog-category-1'));
      await tester.tap(category);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('catalog-subcategory-2')));
      await tester.pump();
      pending.complete(http.Response('Unavailable', 503));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('products-error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('products-retry')));
      await tester.pumpAndSettle();
      expect(find.text('3 productos'), findsOneWidget);
      expect(find.byKey(const Key('products-error')), findsNothing);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('catalog-subcategory-2')),
            )
            .selected,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
