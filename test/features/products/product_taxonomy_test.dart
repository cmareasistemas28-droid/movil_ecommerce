import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/products/data/repositories/api_product_repository.dart';
import 'package:cibermax_movil/features/products/data/repositories/empty_product_repository.dart';

Map<String, dynamic> productsBody() => jsonDecode(
  File('test/fixtures/products_api_three_levels.json').readAsStringSync(),
) as Map<String, dynamic>;

http.Response response(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test(
    'three-level products keep their leaf IDs and ordered ancestors',
    () async {
      final client = MockClient((_) async => response(productsBody()));
      addTearDown(client.close);
      final products = await ApiProductRepository(client: client)
          .fetchProducts(categoryIds: ['4']);
      expect(products.length, 4);
      expect(products.map((p) => p.id).toSet(), {'1', '2', '3', '4'});
      for (final product in products) {
        expect(product.subcategoryId, '91');
        expect(product.categoryAncestorIds, ['22', '4']);
      }
      expect(products.first.priceCents, 85000);
      expect(
        () => products.first.categoryAncestorIds.clear(),
        throwsUnsupportedError,
      );
    },
  );

  test('global products also retain the actual taxonomy ancestry', () async {
    final client = MockClient((_) async => response(productsBody()));
    addTearDown(client.close);
    final products = await ApiProductRepository(client: client).fetchProducts();
    expect(products.first.subcategoryId, '91');
    expect(products.first.categoryAncestorIds, ['22', '4']);
  });

  test('a response from another category is still rejected', () async {
    final client = MockClient((_) async => response(productsBody()));
    addTearDown(client.close);
    await expectLater(
      ApiProductRepository(client: client).fetchProducts(categoryIds: ['2']),
      throwsFormatException,
    );
  });

  test('inconsistent ancestors and taxonomy cycles are rejected', () async {
    for (final cycle in [false, true]) {
      final body = productsBody();
      final row = (body['data'] as List).first as Map<String, dynamic>;
      final parent = (row['subcategoria'] as Map)['categoria'] as Map;
      if (cycle) {
        parent['id_categoria_padre'] = 91;
      } else {
        parent['id_categoria'] = 999;
      }
      final client = MockClient((_) async => response(body));
      addTearDown(client.close);
      await expectLater(
        ApiProductRepository(client: client).fetchProducts(categoryIds: ['4']),
        throwsFormatException,
      );
    }
  });

  test(
    'current API categories and products populate existing catalog filters',
    () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/categorias')) {
          return http.Response(
            File('test/fixtures/categories_api_three_levels.json')
                .readAsStringSync(),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return response(
          request.url.queryParameters['id_categoria'] == '4'
              ? productsBody()
              : {'data': []},
        );
      });
      addTearDown(client.close);
      final shop = ShopController(
        const EmptyProductRepository(),
        categoriesRepository: const DemoCategoryRepository(),
        remoteCategories: ApiCategoryRepository(client: client),
        remoteProducts: ApiProductRepository(client: client),
      );
      addTearDown(shop.dispose);
      await shop.refreshProducts();
      expect(shop.categories.length, 6);
      expect(shop.productsError, isNull);
      expect(shop.products.length, 4);
      expect(shop.productsForCategory('4').length, 4);
      expect(shop.productsForSubcategory('22').length, 4);
      expect(shop.productsForCategory('2'), isEmpty);
      expect(shop.subcategoryFor(shop.products.first).name, 'Impresión');
      expect(shop.categoryFor(shop.products.first).name, 'Informática');
    },
  );
}
