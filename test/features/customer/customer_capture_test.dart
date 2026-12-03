import 'dart:io';
import 'dart:ui' as ui;

import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/app/theme/app_theme.dart';
import 'package:cibermax_movil/features/addresses/presentation/pages/address_form_page.dart';
import 'package:cibermax_movil/features/addresses/presentation/pages/addresses_page.dart';
import 'package:cibermax_movil/features/auth/presentation/providers/auth_scope.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/favorites/presentation/pages/api_favorites_page.dart';
import 'package:cibermax_movil/features/products/data/repositories/empty_product_repository.dart';
import 'package:cibermax_movil/features/reviews/presentation/pages/my_reviews_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/customer_api_fixtures.dart';

ShopController _shop(CustomerHarness harness) => ShopController(
  const EmptyProductRepository(),
  categoriesRepository: DemoCategoryRepository(),
  customer: harness.controller,
);

Widget _app({
  required CustomerHarness harness,
  required ShopController shop,
  required Widget page,
  bool dark = false,
}) => AuthScope(
  controller: harness.auth,
  child: ShopScope(
    controller: shop,
    child: MaterialApp(
      theme: AppTheme.reference(dark: dark),
      locale: const Locale('es', 'PE'),
      supportedLocales: const [Locale('es', 'PE')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
        physics: const ClampingScrollPhysics(),
      ),
      home: page,
    ),
  ),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
  });
}

void main() {
  for (final size in [const Size(393, 852), const Size(1024, 768)]) {
    testWidgets('address form validates offscreen required fields at $size', (
      tester,
    ) async {
      final harness = await CustomerHarness.create();
      addTearDown(harness.dispose);
      final shop = _shop(harness);
      addTearDown(shop.dispose);
      _size(tester, size);
      await tester.pumpWidget(
        _app(
          harness: harness,
          shop: shop,
          page: const AddressFormPage(),
          dark: size.width > 1000,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Form>(find.byType(Form)).child,
        isA<SingleChildScrollView>(),
      );
      await tester.enterText(
        find.byKey(const ValueKey('address-field-3')),
        'Av. Prueba 456',
      );
      await tester.enterText(
        find.byKey(const ValueKey('address-nombre_contacto')),
        '',
      );
      await tester.enterText(
        find.byKey(const ValueKey('address-telefono_contacto')),
        '',
      );
      final save = find.byKey(const Key('save-address'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(6));
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(DropdownButtonFormField<String>),
          matching: find.text('Selecciona un distrito con cobertura.'),
        ),
        findsOneWidget,
      );
      for (final field in ['nombre_contacto', 'telefono_contacto']) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('address-$field')),
            matching: find.text('Completa este campo.'),
          ),
          findsOneWidget,
        );
      }
      expect(
        harness.requests.where((request) => request.method != 'GET'),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('capture synthetic customer layouts at 393x852', (tester) async {
    const image = 'assets/images/printers/hp-515-1.jpg';
    final harness = await CustomerHarness.create(
      respond: (request) {
        if (request.method != 'GET') {
          throw StateError('Captures must not mutate customer data.');
        }
        switch (request.url.path) {
          case '/api/v1/cliente/direcciones':
            return customerJson({
              'data': [
                customerAddressJson(),
                {
                  ...customerAddressJson(
                    id: 12,
                    primary: false,
                    coverage: false,
                    shipping: null,
                  ),
                  'direccion': 'Jr. Ejemplo 456',
                  'referencia': 'Frente al parque de prueba',
                },
              ],
            });
          case '/api/v1/cliente/favoritos':
            return customerJson(
              customerPage([
                for (final id in [7, 8])
                  {
                    ...customerProductJson(
                      id: id,
                      price: id == 7 ? '850.00' : '1200.00',
                    ),
                    'nombre': id == 7
                        ? 'Impresora de prueba'
                        : 'Multifuncional de prueba',
                    'imagen': image,
                    'imagenes': [image],
                  },
              ]),
            );
          case '/api/v1/cliente/resenas':
            final review = customerReviewJson();
            return customerJson(
              customerPage([
                {
                  ...review,
                  'producto': {
                    ...Map<String, Object?>.from(review['producto']! as Map),
                    'imagen': image,
                  },
                },
              ]),
            );
        }
        return null;
      },
    );
    addTearDown(harness.dispose);
    final shop = _shop(harness);
    addTearDown(shop.dispose);
    final oldShadows = debugDisableShadows;
    debugDisableShadows = false;
    try {
      _size(tester, const Size(393, 852));
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);

      await tester.runAsync(() async {
        const directory = String.fromEnvironment('FONT_DIR');
        final roboto = FontLoader('Roboto');
        for (final name in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
          roboto.addFont(
            File('$directory/$name').readAsBytes().then(ByteData.sublistView),
          );
        }
        await roboto.load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        await Directory('design-review').create(recursive: true);
      });

      final boundary = GlobalKey();
      Future<void> show(Widget page) async {
        await tester.pumpWidget(
          _app(
            harness: harness,
            shop: shop,
            page: RepaintBoundary(key: boundary, child: page),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () =>
              precacheImage(const AssetImage(image), boundary.currentContext!),
        );
        await tester.pumpAndSettle();
      }

      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        void repaint(RenderObject object) {
          object.markNeedsPaint();
          object.visitChildren(repaint);
        }

        repaint(render);
        await tester.pump();
        await tester.runAsync(() async {
          final photo = await render.toImage(pixelRatio: 1);
          try {
            expect(photo.width, 393);
            expect(photo.height, 852);
            final data = await photo.toByteData(format: ui.ImageByteFormat.png);
            await File('design-review/$name.png')
                .writeAsBytes(data!.buffer.asUint8List());
          } finally {
            photo.dispose();
          }
        });
      }

      await show(const AddressesPage());
      await capture('customer-addresses');
      await show(AddressFormPage(address: harness.controller.addresses.first));
      await capture('customer-address-form');
      await tester.ensureVisible(find.byKey(const Key('save-address')));
      await capture('customer-address-form-contact');
      await show(const ApiFavoritesPage());
      await capture('customer-favorites');
      await show(const MyReviewsPage());
      await capture('customer-my-reviews');
      expect(
        harness.requests.every((request) => request.method == 'GET'),
        isTrue,
      );
    } finally {
      debugDisableShadows = oldShadows;
    }
  }, skip: !const bool.fromEnvironment('CAPTURE_CUSTOMER'));
}
