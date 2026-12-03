import 'dart:convert';
import 'dart:io';

import 'package:cibermax_movil/features/products/data/product_api_mapper.dart';
import 'package:cibermax_movil/features/products/data/repositories/api_storefront_repository.dart';
import 'package:cibermax_movil/features/products/domain/catalog_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final base = Uri.parse('https://store.example.test/api/v1/');
Map<String, dynamic> rawProduct({int id = 7}) => {
  'id_producto': id,
  'nombre': 'Impresora WiFi',
  'slug': 'impresora-$id',
  'precio_final': 129.5,
  'precio_venta_con_igv': '159.00',
  'stock_libre': 3,
  'codigo_moneda': 'PEN',
  'id_categoria': 91,
  'id_marca': 1,
  'marca': {'nombre': 'HP'},
  'sku': 'SKU-$id',
  'subcategoria': {
    'id_categoria': 91,
    'id_categoria_padre': 22,
    'categoria': {'id_categoria': 22, 'id_categoria_padre': 4},
  },
  'imagen_principal': {
    'url': 'https://cdn.example.test/main.jpg',
    'texto_alternativo': 'Impresora de frente',
  },
};
http.Response response(
  Object value, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

void main() {
  test(
    'filters and optional session survive paginated links without filters',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((r) async {
        requests.add(r);
        final second = r.url.queryParameters['page'] == '2';
        return response({
          'data': [rawProduct(id: second ? 8 : 7)],
          'meta': {'total': 2},
          'links': {'next': second ? null : '?page=2'},
        });
      });
      addTearDown(client.close);
      final repo = ApiStorefrontRepository(base: base, client: client);
      const query = ProductQuery(
        categoryId: '91',
        search: 'Impresora',
        brands: ['1', '10'],
        inStock: true,
        featured: true,
        minDiscount: 10,
        minPriceCents: 5000,
        maxPriceCents: 20000,
        order: 'precio_asc',
        barcode: 'SKU-7',
      );
      final first = await repo.listing(query, token: 'synthetic-token');
      final second = await repo.listing(
        query,
        next: first.next,
        token: 'synthetic-token',
      );
      expect(second.products.single.id, '8');
      expect(first.total, 2);
      for (final r in requests) {
        expect(r.method, 'GET');
        expect(r.body, '');
        expect(r.followRedirects, false);
        expect(r.headers['Authorization'], 'Bearer synthetic-token');
        expect(r.url.queryParameters['id_categoria'], '91');
        expect(r.url.queryParametersAll['id_marca[]'], ['1', '10']);
        expect(r.url.queryParameters['precio_min'], '50.00');
        expect(r.url.queryParameters['precio_max'], '200.00');
        expect(r.url.queryParameters['con_stock'], '1');
        expect(r.url.queryParameters['descuento_min'], '10');
        expect(r.url.queryParameters['codigo_barras'], 'SKU-7');
        expect(r.url.queryParameters['orden'], 'precio_asc');
      }
      final product = first.products.single;
      expect(product.priceCents, 12950);
      expect(product.oldPriceCents, 15900);
      expect(product.categoryAncestorIds, ['22', '4']);
      expect(product.primaryImage, 'https://cdn.example.test/main.jpg');
      expect(product.imageLabels[product.primaryImage], 'Impresora de frente');
    },
  );

  test(
    'guest requests omit bearer and reject pagination to another host',
    () async {
      var calls = 0;
      final client = MockClient((r) async {
        calls++;
        expect(r.headers.containsKey('Authorization'), false);
        return response({
          'data': [],
          'links': {
            'next': 'https://wrong.example.test/api/v1/productos?page=2',
          },
        });
      });
      addTearDown(client.close);
      final repo = ApiStorefrontRepository(base: base, client: client);
      await expectLater(
        repo.listing(const ProductQuery()),
        throwsA(isA<CatalogFailure>()),
      );
      expect(calls, 1);
      await expectLater(
        repo.listing(
          const ProductQuery(),
          next: Uri.parse('https://wrong.example.test/api/v1/productos'),
        ),
        throwsA(isA<CatalogFailure>()),
      );
      expect(calls, 1);
    },
  );

  test('raw detail gallery orders primary first, removes duplicates and preserves prices', () async {
    final j = rawProduct()..remove('imagen_principal');
    j['imagenes'] = [
      {'url': 'https://cdn.example.test/other.jpg', 'orden': 1},
      {
        'url': 'https://cdn.example.test/main.jpg',
        'orden': 9,
        'es_principal': true,
      },
      {'url': 'https://cdn.example.test/main.jpg', 'orden': 3},
    ];
    final client = MockClient((r) async => response({'data': j}));
    addTearDown(client.close);
    final p = await ApiStorefrontRepository(
      base: base,
      client: client,
    ).productById('7');
    expect(p.images, [
      'https://cdn.example.test/main.jpg',
      'https://cdn.example.test/other.jpg',
    ]);
    expect(p.priceCents, 12950);
  });

  test('catalog errors retain HTTP meaning and retry interval', () async {
    for (final code in [401, 404, 429, 500]) {
      final client = MockClient(
        (r) async => response(
          {'message': 'Respuesta de tienda'},
          status: code,
          headers: {'retry-after': '25'},
        ),
      );
      try {
        await expectLater(
          ApiStorefrontRepository(
            base: base,
            client: client,
          ).listing(const ProductQuery()),
          throwsA(
            isA<CatalogFailure>()
                .having((e) => e.status, 'HTTP', code)
                .having((e) => e.message, 'message', 'Respuesta de tienda')
                .having(
                  (e) => e.retryAfter,
                  'retry',
                  code == 429 ? const Duration(seconds: 25) : null,
                ),
          ),
        );
      } finally {
        client.close();
      }
    }
  });

  test(
    'home and suggestions accept simplified products and mobile banners',
    () async {
      final client = MockClient((r) async {
        final p = {
          'id_producto': 7,
          'nombre': 'Impresora',
          'slug': 'impresora',
          'precio': 129,
          'precio_anterior': 159,
          'stock': 4,
          'marca': 'HP',
          'imagen': 'https://cdn.example.test/main.jpg',
          'favorito': true,
        };
        if (r.url.path.endsWith('/sugerencias')) {
          expect(r.url.queryParameters['q'], 'hp');
          return response({
            'data': {
              'productos': [p],
              'marcas': ['HP'],
              'categorias': [
                {'id_categoria': 4, 'nombre': 'Informática'},
              ],
              'relacionadas': ['impresora hp'],
            },
          });
        }
        return response({
          'data': {
            'banners': [
              {
                'titulo': 'Oferta',
                'imagen': 'https://cdn.example.test/wide.jpg',
                'imagen_movil': 'https://cdn.example.test/mobile.jpg',
                'enlace': '/productos?con_stock=1',
              },
            ],
            'destacados': [p],
            'ofertas': [],
            'recien_llegados': [],
          },
        });
      });
      addTearDown(client.close);
      final repo = ApiStorefrontRepository(base: base, client: client);
      final home = await repo.home();
      expect(home.banners.single.image, 'https://cdn.example.test/mobile.jpg');
      expect(home.offers, isEmpty);
      expect(home.featured.single.serverFavorite, true);
      final suggestions = await repo.suggestions('hp');
      expect(suggestions.products.single.priceCents, 12900);
      expect(suggestions.categories.single.id, '4');
      expect(suggestions.brands, ['HP']);
    },
  );

  test('three-level tree fixture still maps leaf ancestry without recomputing discounts', () {
    final rows =
        jsonDecode(
              File('test/fixtures/products_api_three_levels.json')
                  .readAsStringSync(),
            )['data']
            as List;
    for (final row in rows) {
      final product = ProductApiMapper.parse(
        Map<String, dynamic>.from(row),
        base,
      );
      expect(product.subcategoryId, '91');
      expect(product.categoryAncestorIds, ['22', '4']);
    }
  });
}
