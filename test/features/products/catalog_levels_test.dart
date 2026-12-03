import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/products/data/repositories/api_product_repository.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_card.dart';

Map<String, dynamic> fixture(String file) =>
    jsonDecode(File('test/fixtures/$file.json').readAsStringSync())
        as Map<String, dynamic>;

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

class CatalogApi {
  final classRequests = <String>[];
  bool failClass = false;
  Completer<http.Response>? pending;
  late final client = MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/categorias')) {
      return jsonResponse(fixture('categories_api_three_levels'));
    }
    if (path.contains('/categorias/')) {
      final id = request.url.pathSegments.last;
      classRequests.add(id);
      if (id == '22') {
        if (pending != null) return pending!.future;
        if (failClass) return jsonResponse({'message': 'No disponible'}, 503);
        return jsonResponse(fixture('category_class_22'));
      }
      return jsonResponse({
        'data': {'id_categoria': int.parse(id), 'subcategorias': []},
      });
    }
    return jsonResponse(
      request.url.queryParameters['id_categoria'] == '4'
          ? fixture('products_api_three_levels')
          : {'data': []},
    );
  });
}

Future<ShopController> openCatalog(
  WidgetTester tester,
  CatalogApi api, {
  Size size = const Size(393, 852),
  double textScale = 1,
  GlobalKey? boundary,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          padding: const EdgeInsets.only(top: 24, bottom: 24),
          viewPadding: const EdgeInsets.only(top: 24, bottom: 24),
          textScaler: TextScaler.linear(textScale),
        ),
        child: CibermaxApp(
          remoteCategories: ApiCategoryRepository(client: api.client),
          remoteProducts: ApiProductRepository(client: api.client),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final shop = ShopScope.of(tester.element(find.byType(HomePage)));
  await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
  await tester.pumpAndSettle();
  return shop;
}

Future<void> select(WidgetTester tester, String level, String id) async {
  final chip = find.byKey(ValueKey('catalog-$level-$id'));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void top(WidgetTester tester) {
  tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const Key('catalog-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position
      .jumpTo(0);
}

void main() {
  test('subclasses use their class endpoint and reject unrelated or duplicate children', () async {
    var body = fixture('category_class_22');
    final client = MockClient((request) async {
      expect(request.url.path.endsWith('/categorias/22'), isTrue);
      expect(request.headers['Accept'], 'application/json');
      return jsonResponse(body);
    });
    addTearDown(client.close);
    final repo = ApiCategoryRepository(client: client);
    final rows = await repo.fetchSubclasses('22');
    expect(rows.map((r) => r.id), ['89', '90', '91', '92', '93']);
    expect(rows.every((r) => r.classId == '22'), isTrue);
    expect(rows[2].name, 'Multifuncionales');
    body['data']['subcategorias'][0]['activo'] = false;
    expect((await repo.fetchSubclasses('22')).length, 4);
    body = fixture('category_class_22');
    body['data']['subcategorias'][0]['id_categoria_padre'] = 21;
    await expectLater(repo.fetchSubclasses('22'), throwsFormatException);
    body = fixture('category_class_22');
    body['data']['subcategorias'][0]['id_categoria'] = 91;
    await expectLater(repo.fetchSubclasses('22'), throwsFormatException);
  });

  testWidgets('subclasses load lazily, cache by class and allow retry', (
    tester,
  ) async {
    final api = CatalogApi();
    addTearDown(api.client.close);
    final shop = await openCatalog(tester, api);
    expect(api.classRequests, isEmpty);
    api.failClass = true;
    await shop.loadSubclasses('22');
    expect(shop.subclassesError('22'), isNotNull);
    expect(shop.hasLoadedSubclasses('22'), isFalse);
    api.failClass = false;
    await shop.loadSubclasses('22', refresh: true);
    expect(shop.subclassesForClass('22').length, 5);
    await shop.loadSubclasses('22');
    expect(api.classRequests, ['22', '22']);
    await shop.refreshCategories();
    expect(shop.hasLoadedSubclasses('22'), isFalse);
    await shop.loadSubclasses('22');
    expect(api.classRequests.length, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'category, class and subclass selections filter products and reset descendants',
    (tester) async {
      final api = CatalogApi();
      addTearDown(api.client.close);
      await openCatalog(tester, api);
      expect(find.text('Clases'), findsOneWidget);
      expect(find.text('Subclases'), findsOneWidget);
      expect(find.text('Subcategorías'), findsNothing);
      expect(find.text('4 productos'), findsOneWidget);
      expect(find.text('Elige una categoría'), findsOneWidget);
      await select(tester, 'category', '4');
      expect(find.text('Impresión'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalog-subcategory-14')),
        findsNothing,
      );
      await select(tester, 'subcategory', '22');
      await select(tester, 'subclass', '89');
      expect(find.text('0 productos'), findsOneWidget);
      expect(find.byType(ProductCard), findsNothing);
      await select(tester, 'subclass', '91');
      expect(find.text('4 productos'), findsOneWidget);
      expect(find.byType(ProductCard), findsNWidgets(4));
      await select(tester, 'category', '1');
      expect(find.byKey(const ValueKey('catalog-subclass-91')), findsNothing);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('catalog-subcategory-all')),
            )
            .selected,
        isTrue,
      );
      await select(tester, 'category', 'all');
      expect(find.text('4 productos'), findsOneWidget);
      expect(find.text('Elige una clase'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'late subclass responses cannot replace the currently selected class',
    (tester) async {
      final api = CatalogApi();
      addTearDown(api.client.close);
      await openCatalog(tester, api);
      await select(tester, 'category', '4');
      api.pending = Completer<http.Response>();
      final chip = find.byKey(const ValueKey('catalog-subcategory-22'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('catalog-category-1')),
      );
      await tester.tap(find.byKey(const ValueKey('catalog-category-1')));
      await tester.pump();
      api.pending!.complete(jsonResponse(fixture('category_class_22')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('catalog-subclass-91')), findsNothing);
      expect(find.text('Elige una clase'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'four complete product cards fit above the bottom navigation on a phone',
    (tester) async {
      final api = CatalogApi();
      addTearDown(api.client.close);
      await openCatalog(tester, api);
      await select(tester, 'category', '4');
      await select(tester, 'subcategory', '22');
      await select(tester, 'subclass', '91');
      top(tester);
      await tester.pumpAndSettle();
      final cards = find.byType(ProductCard);
      expect(cards, findsNWidgets(4));
      expect(
        tester.getRect(cards.last).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('capture the compact hierarchy with four real fixture products', (
    tester,
  ) async {
    final api = CatalogApi();
    addTearDown(api.client.close);
    final oldShadows = debugDisableShadows;
    debugDisableShadows = false;
    try {
      await tester.runAsync(() async {
        const dir = String.fromEnvironment('FONT_DIR');
        final font = FontLoader('Roboto');
        for (final name in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
          font.addFont(
            File('$dir/$name').readAsBytes().then(ByteData.sublistView),
          );
        }
        await font.load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      final boundary = GlobalKey();
      await openCatalog(tester, api, boundary: boundary);
      Future<void> capture(String name) async {
        top(tester);
        await tester.pumpAndSettle();
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final photo = await render.toImage(pixelRatio: 2);
          final bytes = await photo.toByteData(format: ui.ImageByteFormat.png);
          await File('design-review/$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          photo.dispose();
        });
      }

      await capture('catalog-hierarchy-all');
      await select(tester, 'category', '4');
      await select(tester, 'subcategory', '22');
      await select(tester, 'subclass', '91');
      await capture('catalog-hierarchy-selected');
    } finally {
      debugDisableShadows = oldShadows;
    }
  }, skip: !const bool.fromEnvironment('CAPTURE_CATALOG_LEVELS'));
}
