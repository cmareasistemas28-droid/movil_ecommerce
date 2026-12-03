import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_catalog_app.dart';

import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/app/theme/app_theme.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_content.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_collection_page.dart';
import 'package:cibermax_movil/features/home/presentation/providers/home_catalog.dart';

import '../../support/demo_product_repository.dart';

import 'package:cibermax_movil/features/products/presentation/pages/catalog_page.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_card.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/notifications/presentation/pages/notifications_page.dart';
import 'package:cibermax_movil/features/cart/presentation/pages/cart_page.dart';

Future<void> reveal(WidgetTester tester, Finder finder) async {
  final scroll = find
      .descendant(
        of: find.byKey(const PageStorageKey('home-scroll')),
        matching: find.byType(Scrollable),
      )
      .first;
  for (var i = 0; i < 70 && finder.evaluate().isEmpty; i++) {
    await tester.drag(scroll, const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  expect(finder, findsWidgets);
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: .5);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'home selections use source prices, real discounts, sales and interests',
    () async {
      final shop = ShopController(
        const DemoProductRepository(),
        categoriesRepository: const DemoCategoryRepository(),
      );
      addTearDown(shop.dispose);
      final catalog = HomeCatalog(shop);
      expect(catalog.search('EPSON L3160').length, 20);
      expect(catalog.search('missing brand'), isEmpty);
      final offers = catalog.productsFor(HomeProductGroup.offers);
      expect(offers, isNotEmpty);
      expect(offers.every(HomeCatalog.hasDiscount), isTrue);
      for (final product in offers) {
        expect(
          identical(
            product,
            shop.products.firstWhere((p) => p.id == product.id),
          ),
          isTrue,
        );
      }
      expect(catalog.productsFor(HomeProductGroup.newest), shop.products);
      final desired = shop.products.firstWhere(
        (p) => p.id == 'hp-smart-tank-515',
      );
      shop.toggleFavorite(desired.id);
      expect(
        catalog.productsFor(HomeProductGroup.recommended).first.subcategoryId,
        desired.subcategoryId,
      );
      await shop.saveAddress(
        department: 'Junín',
        province: 'Huancayo',
        district: 'El Tambo',
        street: 'Calle 123',
      );
      final sold = shop.products.firstWhere(
        (p) => p.id == 'epson-ecotank-l3110',
      );
      shop.add(sold, 3);
      await shop.placeOrder();
      expect(
        catalog.productsFor(HomeProductGroup.bestSellers).first.id,
        sold.id,
      );
      expect(shop.products.first.id, 'hp-smart-tank-315');
    },
  );

  testWidgets('home search filters by name or brand and restores sections', (
    tester,
  ) async {
    await tester.pumpWidget(const TestCatalogApp());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-promotions')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('home-search')), 'Epson L3160');
    await tester.pumpAndSettle();
    expect(find.text('20 productos'), findsOneWidget);
    expect(find.byKey(const Key('home-promotions')), findsNothing);
    expect(
      tester
          .widgetList<ProductCard>(find.byType(ProductCard))
          .every((c) => c.product.name.contains('L3160')),
      isTrue,
    );
    await tester.enterText(find.byKey(const Key('home-search')), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('No encontramos productos'), findsOneWidget);
    await tester.tap(find.byTooltip('Limpiar búsqueda'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-promotions')), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('header, categories, promotions and offer collection navigate', (
    tester,
  ) async {
    await tester.pumpWidget(const TestCatalogApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-notifications')));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsPage), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-cart')));
    await tester.pumpAndSettle();
    expect(find.byType(CartPage), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Inicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Siguiente promoción'));
    await tester.pumpAndSettle();
    expect(find.text('Descubre tu próximo equipo'), findsOneWidget);
    await tester.tap(find.byTooltip('Promoción anterior'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver oferta'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-add')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final category = find.byKey(const ValueKey('home-category-impresoras'));
    await reveal(tester, category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CatalogPage>(find.byType(CatalogPage)).categoryId,
      'impresoras',
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final allCategories = find.byKey(const Key('home-all-categories'));
    await reveal(tester, allCategories);
    await tester.tap(allCategories);
    await tester.pumpAndSettle();
    expect(find.text('Todas las categorías'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final offers = find.byKey(const ValueKey('home-all-offers'));
    await reveal(tester, offers);
    await tester.tap(offers);
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeCollectionPage>(find.byType(HomeCollectionPage)).group,
      HomeProductGroup.offers,
    );
    expect(
      tester
          .widgetList<ProductCard>(find.byType(ProductCard))
          .every((c) => HomeCatalog.hasDiscount(c.product)),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('home product controls share cart and favorites with the store', (
    tester,
  ) async {
    await tester.pumpWidget(const TestCatalogApp());
    await tester.pumpAndSettle();
    final shop = ShopScope.of(tester.element(find.byType(HomePage)));
    final product = shop.products.firstWhere(
      (p) => p.id == 'epson-ecotank-l3160',
    );
    final add = find.byTooltip('Agregar ${product.name}');
    await reveal(tester, add);
    await tester.tap(add.first);
    await tester.pump();
    expect(shop.quantityOf(product.id), 1);
    final heart = find.byTooltip('Agregar a favoritos: ${product.name}');
    await reveal(tester, heart);
    await tester.tap(heart.first);
    await tester.pump();
    expect(shop.isFavorite(product.id), isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  for (final layout in [
    (size: const Size(320, 740), scale: 1.0, dark: false),
    (size: const Size(375, 812), scale: 2.0, dark: false),
    (size: const Size(812, 375), scale: 2.0, dark: true),
    (size: const Size(1024, 768), scale: 1.0, dark: true),
  ]) {
    testWidgets(
      'home fits ${layout.size} text=${layout.scale} dark=${layout.dark}',
      (tester) async {
        tester.view.physicalSize = layout.size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = layout.scale;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
        });
        final shop = ShopController(
          const DemoProductRepository(),
          categoriesRepository: const DemoCategoryRepository(),
        );
        addTearDown(shop.dispose);
        await tester.pumpWidget(
          ShopScope(
            controller: shop,
            child: MaterialApp(
              theme: AppTheme.reference(dark: layout.dark),
              home: Scaffold(body: HomeContent(onCart: () {})),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final scroll = find
            .descendant(
              of: find.byKey(const PageStorageKey('home-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        for (var i = 0; i < 32; i++) {
          await tester.drag(scroll, const Offset(0, -250));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.byKey(const Key('home-benefits')), findsOneWidget);
      },
    );
  }
}
