import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/app/theme/app_theme.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_scope.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/login_page.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/products/data/repositories/empty_product_repository.dart';
import 'package:cibermax_movil/features/favorites/presentation/pages/api_favorites_page.dart';

import '../../support/customer_api_fixtures.dart';

Map<String, Object?> _favorite() => {
  ...customerProductJson(),
  'imagen': null,
  'imagenes': [],
};

Future<ShopController> _open(
  WidgetTester tester,
  CustomerHarness harness, {
  Size? size,
}) async {
  if (size != null) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
  final shop = ShopController(
    const EmptyProductRepository(),
    categoriesRepository: const DemoCategoryRepository(),
    customer: harness.controller,
  );
  addTearDown(shop.dispose);
  await tester.pumpWidget(
    AuthScope(
      controller: harness.auth,
      child: ShopScope(
        controller: shop,
        child: MaterialApp(
          theme: AppTheme.reference(),
          home: const ApiFavoritesPage(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return shop;
}

void main() {
  testWidgets('guest favorites sends no private requests and opens login', (
    tester,
  ) async {
    final harness = await CustomerHarness.create(signedIn: false);
    addTearDown(harness.dispose);
    await _open(tester, harness);
    expect(harness.requests, isEmpty);
    expect(find.text('Inicia sesión para continuar'), findsOneWidget);
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(harness.requests, isEmpty);
  });

  testWidgets(
    'API wishlist shows its products even when the catalog is empty, without category filters',
    (tester) async {
      final harness = await CustomerHarness.create(
        respond: (request) {
          if (request.url.path.endsWith('/favoritos')) {
            return customerJson(customerPage([_favorite()]));
          }
          return null;
        },
      );
      addTearDown(harness.dispose);
      final shop = await _open(tester, harness);
      expect(shop.products, isEmpty);
      expect(find.text('Producto de prueba'), findsOneWidget);
      expect(find.text('1 favorito'), findsOneWidget);
      expect(find.text('Categorías'), findsNothing);
      expect(find.text('Subcategorías'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'removing a wishlist heart calls DELETE by product ID then refreshes the real list',
    (tester) async {
      var selected = true;
      final harness = await CustomerHarness.create(
        respond: (request) {
          if (request.method == 'DELETE' &&
              request.url.path.endsWith('/favoritos/7')) {
            selected = false;
            return customerJson({
              'data': {'favorito': false, 'cantidad': 0},
            });
          }
          if (request.url.path.endsWith('/favoritos')) {
            return customerJson(customerPage([if (selected) _favorite()]));
          }
          return null;
        },
      );
      addTearDown(harness.dispose);
      await _open(tester, harness);
      await tester.tap(
        find.byTooltip('Quitar de favoritos: Producto de prueba'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Producto de prueba'), findsNothing);
      expect(find.text('Guarda lo que te gusta'), findsOneWidget);
      expect(harness.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    },
  );

  testWidgets('logout removes private wishlist content immediately', (
    tester,
  ) async {
    final harness = await CustomerHarness.create(
      respond: (request) => request.url.path.endsWith('/favoritos')
          ? customerJson(customerPage([_favorite()]))
          : null,
    );
    addTearDown(harness.dispose);
    await _open(tester, harness);
    expect(find.text('Producto de prueba'), findsOneWidget);
    await harness.auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Producto de prueba'), findsNothing);
    expect(find.text('Inicia sesión para continuar'), findsOneWidget);
  });

  for (final size in [const Size(375, 812), const Size(812, 375)]) {
    testWidgets('remote favorites stays readable at $size with large text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final harness = await CustomerHarness.create(
        respond: (request) => request.url.path.endsWith('/favoritos')
            ? customerJson(customerPage([_favorite()]))
            : null,
      );
      addTearDown(harness.dispose);
      await _open(tester, harness, size: size);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
