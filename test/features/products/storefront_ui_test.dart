import 'dart:io';
import 'dart:ui' as ui;

import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/customer/data/api_customer_repository.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/products/data/repositories/api_storefront_repository.dart';
import 'package:cibermax_movil/features/products/presentation/pages/catalog_page.dart';
import 'package:cibermax_movil/features/products/presentation/pages/product_detail_page.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_card.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_gallery.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/customer_api_fixtures.dart';
import 'storefront_api_test.dart' show base, rawProduct, response;

class StoreApi {
  final requests = <http.Request>[];
  bool unavailable = false;
  late final client = MockClient((r) async {
    requests.add(r);
    final path = r.url.path;
    if (path.endsWith('/categorias')) {
      return response({
        'data': [
          {
            'id_categoria': 4,
            'nombre': 'Informática',
            'hijos': [
              {
                'id_categoria': 22,
                'id_categoria_padre': 4,
                'nivel': 2,
                'nombre': 'Impresión',
                'hijos': [
                  {
                    'id_categoria': 91,
                    'id_categoria_padre': 22,
                    'nombre': 'Multifuncionales',
                  },
                ],
              },
            ],
          },
        ],
      });
    }
    if (path.endsWith('/marcas')) {
      return response({
        'data': [
          {'id_marca': 1, 'nombre': 'HP', 'productos': 4},
        ],
      });
    }
    if (path.endsWith('/inicio')) {
      return response({
        'data': {
          'recien_llegados': [short(7), short(8)],
        },
      });
    }
    if (path.endsWith('/sugerencias')) {
      return response({
        'data': {
          'productos': [short(7)],
          'marcas': ['HP'],
        },
      });
    }
    if (path.endsWith('/productos')) {
      final page2 = r.url.queryParameters['page'] == '2';
      return response({
        'data': [
          for (final id in page2 ? [9, 10] : [7, 8])
            rawProduct(id: id)..remove('imagen_principal'),
        ],
        'meta': {'total': 4},
        'links': {'next': page2 ? null : '?page=2'},
      });
    }
    if (path.endsWith('/resenas')) return response(customerPage([]));
    if (path.contains('/tienda/productos/')) {
      if (unavailable) {
        return response({'message': 'Producto no disponible.'}, status: 404);
      }
      final id = int.parse(path.split('-').last);
      final details = customerDetailsJson(
        state: 'invitado',
        product: {
          ...short(id),
          'caracteristicas': ['Impresión inalámbrica'],
          'imagenes': [
            'https://cdn.example.test/one.jpg',
            'https://cdn.example.test/two.jpg',
          ],
          'especificaciones': {'Conexión': 'WiFi'},
        },
      );
      final data = Map<String, dynamic>.from(details['data'] as Map)
        ..addAll({
          'id_subcategoria': 91,
          'ruta_categorias': [
            {'id_categoria': 4, 'nombre': 'Informática'},
            {'id_categoria': 22, 'nombre': 'Impresión'},
            {'id_categoria': 91, 'nombre': 'Multifuncionales'},
          ],
          'relacionados': [short(8)],
        });
      return response({'data': data});
    }
    throw StateError('Unexpected mock request: ${r.url}');
  });
  Map<String, Object?> short(int id) => {
    'id_producto': id,
    'nombre': 'Impresora WiFi $id',
    'slug': 'impresora-$id',
    'precio': 129.5,
    'precio_anterior': 159,
    'stock': 3,
    'marca': 'HP',
    'imagen': null,
  };
  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double scale = 1,
    GlobalKey? boundary,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final repo = ApiStorefrontRepository(base: base, client: client);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: CibermaxApp(
            catalogRepository: repo,
            remoteProducts: repo,
            remoteCategories: ApiCategoryRepository(
              endpoint: base.resolve('categorias'),
              client: client,
            ),
            customerRepository: ApiCustomerRepository(
              base: base,
              client: client,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
  }

  Future<void> catalog(WidgetTester tester) async {
    await start(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
    await tester.pumpAndSettle();
  }

  void dispose() => client.close();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'remote catalog cascades three levels, searches and applies brand/price/stock filters',
    (tester) async {
      final api = StoreApi();
      addTearDown(api.dispose);
      await api.catalog(tester);
      for (final id in ['4', '22', '91']) {
        final level = id == '4'
            ? 'category'
            : id == '22'
            ? 'subcategory'
            : 'subclass';
        await tapVisible(tester, find.byKey(ValueKey('catalog-$level-$id')));
        expect(
          api.requests
              .where((r) => r.url.path.endsWith('/productos'))
              .last
              .url
              .queryParameters['id_categoria'],
          id,
        );
      }
      final search = find.descendant(
        of: find.byType(CatalogPage),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(search);
      await tester.enterText(search, 'HP');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        api.requests
            .where((r) => r.url.path.endsWith('/productos'))
            .last
            .url
            .queryParameters['buscar'],
        'HP',
      );
      await tapVisible(tester, find.byTooltip('Filtrar y ordenar'));
      await tester.enterText(find.byKey(const Key('filter-min-price')), '100');
      await tester.enterText(find.byKey(const Key('filter-max-price')), '200');
      await tapVisible(tester, find.text('Solo con stock'));
      await tapVisible(tester, find.widgetWithText(CheckboxListTile, 'HP'));
      await tapVisible(tester, find.byKey(const Key('apply-product-filters')));
      final q = api.requests
          .where((r) => r.url.path.endsWith('/productos'))
          .last
          .url
          .queryParameters;
      expect(q['precio_min'], '100.00');
      expect(q['precio_max'], '200.00');
      expect(q['con_stock'], '1');
      expect(q['id_marca[]'], '1');
      expect(q['id_categoria'], '91');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pagination appends products without replacing the existing cards',
    (tester) async {
      final api = StoreApi();
      addTearDown(api.dispose);
      await api.catalog(tester);
      expect(find.text('4 productos'), findsOneWidget);
      await tapVisible(tester, find.text('Cargar más productos'));
      final catalog = tester.widget<CatalogPage>(find.byType(CatalogPage));
      expect(catalog.embedded, true);
      expect(api.requests.last.url.queryParameters['page'], '2');
      expect(find.text('Cargar más productos'), findsNothing);
      expect(find.byType(ProductCard), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'opening a product immediately loads gallery, features, breadcrumbs and related products',
    (tester) async {
      final api = StoreApi();
      addTearDown(api.dispose);
      await api.catalog(tester);
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(ProductCard).first,
          matching: find.text('Impresora WiFi'),
        ),
      );
      expect(find.byType(ProductDetailPage), findsOneWidget);
      expect(
        api.requests.any(
          (r) => r.url.path.endsWith('/tienda/productos/impresora-7'),
        ),
        true,
      );
      final gallery = tester.widget<ProductGallery>(
        find.byType(ProductGallery),
      );
      expect(gallery.product.images, hasLength(2));
      expect(find.text('Características'), findsOneWidget);
      expect(find.text('• Impresión inalámbrica'), findsOneWidget);
      expect(find.text('Productos relacionados'), findsOneWidget);
      expect(find.byKey(const ValueKey('product-photo-1')), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('product-photo-1')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('404 disables purchase instead of using stale stock', (
    tester,
  ) async {
    final api = StoreApi();
    addTearDown(api.dispose);
    api.unavailable = true;
    await api.catalog(tester);
    await tapVisible(
      tester,
      find.descendant(
        of: find.byType(ProductCard).first,
        matching: find.text('Impresora WiFi'),
      ),
    );
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('detail-add')),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Producto no disponible'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'home hides empty remote selections and search opens the API catalog',
    (tester) async {
      final api = StoreApi();
      addTearDown(api.dispose);
      await api.start(tester);
      expect(find.text('Productos destacados'), findsNothing);
      expect(find.text('Ofertas del día'), findsNothing);
      await tapVisible(tester, find.byKey(const Key('home-search')));
      expect(find.byType(CatalogPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets('remote filters fit narrow screens at text scale $scale', (
      tester,
    ) async {
      final api = StoreApi();
      addTearDown(api.dispose);
      await api.start(tester, size: const Size(320, 740), scale: scale);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byTooltip('Filtrar y ordenar'));
      await tapVisible(tester, find.byKey(const Key('apply-product-filters')));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('capture remote catalog', (tester) async {
    final api = StoreApi();
    addTearDown(api.dispose);
    final key = GlobalKey();
    await api.start(tester, boundary: key);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await tester.runAsync(
      () =>
          File('design-review/catalog-api-guide.png')
              .writeAsBytes(bytes!.buffer.asUint8List()),
    );
    image.dispose();
    expect(tester.takeException(), isNull);
  }, skip: !const bool.fromEnvironment('CAPTURE_CATALOG_GUIDE'));
}
