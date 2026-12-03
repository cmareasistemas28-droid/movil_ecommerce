import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/home/presentation/providers/home_catalog.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_card.dart';

void main() {
  testWidgets(
    'real app has no demo products and retains API category browsing',
    (tester) async {
      final fixture = File('test/fixtures/categories_api.json')
          .readAsStringSync();
      final client = MockClient((_) async => http.Response(fixture, 200));
      addTearDown(client.close);
      await tester.pumpWidget(
        CibermaxApp(remoteCategories: ApiCategoryRepository(client: client)),
      );
      await tester.pumpAndSettle();
      final shop = ShopScope.of(tester.element(find.byType(HomePage)));
      expect(shop.products, isEmpty);
      expect(shop.categories.length, 8);
      expect(shop.subcategories.length, 27);
      expect(find.byType(ProductCard), findsNothing);
      for (final group in HomeProductGroup.values) {
        expect(HomeCatalog(shop).productsFor(group), isEmpty);
      }
      await tester.tap(find.widgetWithText(NavigationDestination, 'Productos'));
      await tester.pumpAndSettle();
      expect(find.text('0 productos'), findsOneWidget);
      final category = find.byKey(const ValueKey('catalog-category-26'));
      await Scrollable.ensureVisible(tester.element(category), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(category);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('catalog-subcategory-27')),
        findsOneWidget,
      );
      expect(find.text('0 productos'), findsOneWidget);
      expect(find.byType(ProductCard), findsNothing);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Carrito'));
      await tester.pumpAndSettle();
      expect(shop.items, isEmpty);
      expect(find.text('Explorar productos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
