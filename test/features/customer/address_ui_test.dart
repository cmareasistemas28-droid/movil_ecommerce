import 'dart:async';
import 'dart:convert';

import 'package:cibermax_movil/app/store/customer_account.dart';
import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/app/theme/app_theme.dart';
import 'package:cibermax_movil/features/addresses/presentation/pages/address_form_page.dart';
import 'package:cibermax_movil/features/addresses/presentation/pages/addresses_page.dart';
import 'package:cibermax_movil/features/addresses/presentation/widgets/checkout_addresses.dart';
import 'package:cibermax_movil/features/categories/data/repositories/demo_category_repository.dart';
import 'package:cibermax_movil/features/products/data/repositories/empty_product_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../support/customer_api_fixtures.dart';

const _addressesPath = '/api/v1/cliente/direcciones';
const _checkout = Scaffold(
  body: SingleChildScrollView(child: CheckoutAddresses()),
);

List<http.Request> _mutations(CustomerHarness harness) =>
    harness.requests.where((request) => request.method != 'GET').toList();

Finder _field(String name) => find.byKey(
  ValueKey(name == 'direccion' ? 'address-field-3' : 'address-$name'),
);

TextFormField _textField(WidgetTester tester, String name) =>
    tester.widget<TextFormField>(_field(name));

Future<
  ({
    ShopController shop,
    NavigatorState navigator,
    MemoryCustomerAccountRepository local,
  })
>
_mount(WidgetTester tester, CustomerHarness harness, Widget page) async {
  // Keep every field visible so these tests exercise validation and requests,
  // independently of keyboard scrolling and screen-size tests.
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  addTearDown(harness.dispose);
  final local = MemoryCustomerAccountRepository();
  final shop = ShopController(
    const EmptyProductRepository(),
    categoriesRepository: DemoCategoryRepository(),
    accountRepository: local,
    customer: harness.controller,
  );
  addTearDown(shop.dispose);
  await tester.pumpWidget(
    ShopScope(
      controller: shop,
      child: MaterialApp(
        theme: AppTheme.reference(dark: false),
        home: const Scaffold(body: Text('Inicio de prueba')),
      ),
    ),
  );
  final navigator = tester.state<NavigatorState>(find.byType(Navigator));
  await _open(tester, navigator, page);
  return (shop: shop, navigator: navigator, local: local);
}

Future<void> _open(
  WidgetTester tester,
  NavigatorState navigator,
  Widget page,
) async {
  unawaited(navigator.push<String>(MaterialPageRoute(builder: (_) => page)));
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _chooseDistrict(
  WidgetTester tester, {
  String district = 'Huancayo',
}) async {
  await _press(tester, find.byType(DropdownButtonFormField<String>));
  await tester.tap(find.text(district).last);
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester) async {
  await _chooseDistrict(tester);
  await tester.enterText(_field('direccion'), 'Av. Borrador 456');
}

void main() {
  for (final entry in <String, Widget>{
    'address form': const AddressFormPage(),
    'address list': const AddressesPage(),
    'checkout selector': _checkout,
  }.entries) {
    testWidgets(
      'guest ${entry.key} shows login without private requests or POST',
      (tester) async {
        final harness = await CustomerHarness.create(signedIn: false);
        await _mount(tester, harness, entry.value);

        expect(find.text('Inicia sesión para continuar'), findsOneWidget);
        expect(find.text('Iniciar sesión'), findsOneWidget);
        expect(find.byType(Form), findsNothing);
        expect(find.byKey(const Key('save-address')), findsNothing);
        expect(find.text('Agregar dirección'), findsNothing);
        expect(harness.requests, isEmpty);
        expect(_mutations(harness), isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('form prefills contact and sends the selected backend ubigeo', (
    tester,
  ) async {
    Map<String, Object?>? saved;
    final harness = await CustomerHarness.create(
      respond: (request) {
        if (request.method == 'GET' && request.url.path == '/api/v1/tienda') {
          return customerJson({
            'data': {
              'tarifas_envio': [
                {
                  'ubigeo': '120101',
                  'distrito': 'Huancayo',
                  'costo': '8.50',
                  'plazo': '24 horas',
                },
                {
                  'ubigeo': '120114',
                  'distrito': 'El Tambo',
                  'costo': '5.00',
                  'plazo': '48 horas',
                },
              ],
            },
          });
        }
        if (request.method == 'POST' && request.url.path == _addressesPath) {
          saved = {
            ...customerAddressJson(id: 12),
            ...Map<String, Object?>.from(jsonDecode(request.body) as Map),
            'distrito': 'El Tambo',
            'costo_envio': '5.00',
            'plazo_entrega': '48 horas',
          };
          return customerJson({'data': saved}, status: 201);
        }
        if (request.method == 'GET' &&
            request.url.path == _addressesPath &&
            saved != null) {
          return customerJson({
            'data': [saved],
          });
        }
        return null;
      },
    );
    final mounted = await _mount(tester, harness, const AddressFormPage());

    expect(
      _textField(tester, 'nombre_contacto').controller!.text,
      'Cliente 101 Prueba',
    );
    expect(
      _textField(tester, 'telefono_contacto').controller!.text,
      '900000001',
    );
    for (var index = 0; index < 2; index++) {
      final field = find.byKey(ValueKey('address-field-$index'));
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: field, matching: find.byType(TextField)),
            )
            .readOnly,
        isTrue,
      );
    }
    await _chooseDistrict(tester, district: 'El Tambo');
    expect(find.text('Envío: S/ 5.00'), findsOneWidget);
    expect(find.text('Plazo: 48 horas'), findsOneWidget);
    await tester.enterText(_field('direccion'), '  Jr. Prueba 789  ');
    await tester.enterText(_field('nombre_contacto'), '  Contacto nuevo  ');
    await tester.enterText(_field('telefono_contacto'), '912345678');
    await tester.enterText(_field('referencia'), '  Frente al parque  ');
    await _press(tester, find.byKey(const Key('save-address')));

    final request = _mutations(harness).single;
    expect(request.method, 'POST');
    expect(request.url.path, _addressesPath);
    expect(request.headers['Authorization'], 'Bearer $customerToken');
    expect(jsonDecode(request.body), {
      'direccion': 'Jr. Prueba 789',
      'ubigeo': '120114',
      'nombre_contacto': 'Contacto nuevo',
      'telefono_contacto': '912345678',
      'referencia': 'Frente al parque',
    });
    expect(find.byType(AddressFormPage), findsNothing);
    expect(mounted.shop.selectedAddress?.id, '12');
    expect(mounted.local.load().addresses, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'invalid phone prevents POST and 422 errors appear inside each field',
    (tester) async {
      const errors = {
        'ubigeo': 'Revisa el distrito elegido.',
        'direccion': 'Revisa la dirección de entrega.',
        'nombre_contacto': 'Revisa el nombre de contacto.',
        'telefono_contacto': 'Revisa el celular de contacto.',
        'referencia': 'Revisa la referencia de entrega.',
      };
      final harness = await CustomerHarness.create(
        respond: (request) =>
            request.method == 'POST' && request.url.path == _addressesPath
            ? customerJson({
                'message': 'Revisa los datos de envío.',
                'errors': {
                  for (final entry in errors.entries) entry.key: [entry.value],
                },
              }, status: 422)
            : null,
      );
      await _mount(tester, harness, const AddressFormPage());
      await _fill(tester);
      await tester.enterText(_field('telefono_contacto'), '812345678');
      await _press(tester, find.byKey(const Key('save-address')));
      expect(_mutations(harness), isEmpty);
      expect(
        find.descendant(
          of: _field('telefono_contacto'),
          matching: find.text(
            'Ingresa un celular de 9 dígitos que empiece con 9.',
          ),
        ),
        findsOneWidget,
      );

      await tester.enterText(_field('telefono_contacto'), '912345678');
      await _press(tester, find.byKey(const Key('save-address')));
      expect(_mutations(harness), hasLength(1));
      expect(find.text('Revisa los datos de envío.'), findsOneWidget);
      for (final entry in errors.entries) {
        final field = entry.key == 'ubigeo'
            ? find.byType(DropdownButtonFormField<String>)
            : _field(entry.key);
        expect(
          find.descendant(of: field, matching: find.text(entry.value)),
          findsOneWidget,
        );
      }
      expect(
        _textField(tester, 'direccion').controller!.text,
        'Av. Borrador 456',
      );
      expect(
        _textField(tester, 'nombre_contacto').controller!.text,
        'Cliente 101 Prueba',
      );

      await tester.enterText(_field('direccion'), 'Av. Corregida 456');
      await tester.pumpAndSettle();
      expect(find.text(errors['direccion']!), findsNothing);
      expect(find.text(errors['nombre_contacto']!), findsOneWidget);
      expect(_mutations(harness), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid submits send one POST and keep save disabled until completion',
    (tester) async {
      final response = Completer<http.Response>();
      final harness = await CustomerHarness.create(
        respond: (request) =>
            request.method == 'POST' && request.url.path == _addressesPath
            ? response.future
            : null,
      );
      await _mount(tester, harness, const AddressFormPage());
      await _fill(tester);
      final save = tester
          .widget<FilledButton>(find.byKey(const Key('save-address')))
          .onPressed!;
      save();
      save();
      await tester.pump();
      expect(_mutations(harness), hasLength(1));
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save-address')))
            .onPressed,
        isNull,
      );
      expect(find.text('Guardando…'), findsOneWidget);
      response.complete(
        customerJson({'message': 'Error de prueba.'}, status: 503),
      );
      await tester.pumpAndSettle();
      expect(find.text('Error de prueba.'), findsOneWidget);
      expect(_mutations(harness), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'principal action updates remote list and checkout disables uncovered addresses',
    (tester) async {
      var primary = 11;
      final harness = await CustomerHarness.create(
        respond: (request) {
          if (request.method == 'GET' && request.url.path == _addressesPath) {
            return customerJson({
              'data': [
                for (final id in [11, 12, 13, 14])
                  {
                    ...customerAddressJson(
                      id: id,
                      primary: id == primary,
                      coverage: id != 13,
                      shipping: id >= 13
                          ? null
                          : id == 11
                          ? '12.00'
                          : '8.50',
                    ),
                    'direccion': 'Av. Prueba $id',
                  },
              ],
            });
          }
          if (request.method == 'PATCH' &&
              request.url.path == '$_addressesPath/12/principal') {
            primary = 12;
            return http.Response('', 204);
          }
          return null;
        },
      );
      final mounted = await _mount(tester, harness, const AddressesPage());
      final second = find.byKey(const ValueKey('saved-address-12'));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('saved-address-11')),
          matching: find.text('Principal'),
        ),
        findsOneWidget,
      );
      expect(find.text('Contacto de prueba · 900000001'), findsNWidgets(4));
      await _press(
        tester,
        find.descendant(of: second, matching: find.text('Hacer principal')),
      );
      expect(
        find.descendant(of: second, matching: find.text('Principal')),
        findsOneWidget,
      );
      final request = _mutations(harness).single;
      expect(request.method, 'PATCH');
      expect(request.url.path, '$_addressesPath/12/principal');
      expect(request.headers['Authorization'], 'Bearer $customerToken');

      mounted.navigator.pop();
      await tester.pumpAndSettle();
      await _open(tester, mounted.navigator, _checkout);
      expect(mounted.shop.shippingCents, 850);
      for (final id in ['13', '14']) {
        final tile = find.byKey(ValueKey('checkout-address-$id'));
        expect(tester.widget<RadioListTile<String>>(tile).enabled, isFalse);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(mounted.shop.selectedAddress?.id, '12');
      }
      expect(find.text('Sin cobertura de entrega'), findsOneWidget);
      expect(find.text('Tarifa de envío no disponible'), findsOneWidget);
      await _press(tester, find.byKey(const ValueKey('checkout-address-11')));
      expect(mounted.shop.selectedAddress?.id, '11');
      expect(mounted.shop.shippingCents, 1200);
      expect(_mutations(harness), hasLength(1));
      expect(mounted.local.load().addresses, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'logout and a new session clear editing ID, draft and inline errors',
    (tester) async {
      final harness = await CustomerHarness.create(
        respond: (request) =>
            ['PUT', 'POST'].contains(request.method) &&
                request.url.path.startsWith(_addressesPath)
            ? customerJson({
                'message': request.method == 'PUT'
                    ? 'Datos anteriores inválidos.'
                    : 'Revisa el nuevo borrador.',
                'errors': request.method == 'PUT'
                    ? {
                        'nombre_contacto': ['Error de la sesión anterior.'],
                      }
                    : {
                        'direccion': ['Completa la nueva dirección.'],
                      },
              }, status: 422)
            : null,
      );
      await _mount(
        tester,
        harness,
        AddressFormPage(address: harness.controller.addresses.single),
      );
      await tester.enterText(_field('direccion'), 'Borrador privado anterior');
      await tester.enterText(_field('nombre_contacto'), 'Contacto anterior');
      await tester.enterText(_field('referencia'), 'Referencia anterior');
      await _press(tester, find.byKey(const Key('save-address')));
      expect(find.text('Error de la sesión anterior.'), findsOneWidget);
      expect(_mutations(harness).single.method, 'PUT');

      expect(await harness.auth.signOut(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(Form), findsNothing);
      expect(find.text('Inicia sesión para continuar'), findsOneWidget);
      expect(find.text('Borrador privado anterior'), findsNothing);
      final requestsAfterLogout = harness.requests.length;
      await tester.pump(const Duration(seconds: 1));
      expect(harness.requests, hasLength(requestsAfterLogout));

      await harness.signIn(userId: 102);
      await tester.pumpAndSettle();
      expect(find.text('Nueva dirección'), findsOneWidget);
      expect(_textField(tester, 'direccion').controller!.text, isEmpty);
      expect(_textField(tester, 'referencia').controller!.text, isEmpty);
      expect(
        _textField(tester, 'nombre_contacto').controller!.text,
        'Cliente 102 Prueba',
      );
      expect(
        _textField(tester, 'telefono_contacto').controller!.text,
        '900000001',
      );
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byType(DropdownButtonFormField<String>),
            )
            .initialValue,
        isNull,
      );
      expect(find.text('Error de la sesión anterior.'), findsNothing);
      await _fill(tester);
      await _press(tester, find.byKey(const Key('save-address')));
      final request = _mutations(harness).last;
      expect(request.method, 'POST');
      expect(request.url.path, _addressesPath);
      expect(request.headers['Authorization'], 'Bearer fixture-token-102');
      expect(
        jsonDecode(request.body),
        containsPair('nombre_contacto', 'Cliente 102 Prueba'),
      );
      expect(jsonDecode(request.body), containsPair('referencia', null));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a late save from the old session cannot close the new session form',
    (tester) async {
      final response = Completer<http.Response>();
      final harness = await CustomerHarness.create(
        respond: (request) =>
            request.method == 'POST' && request.url.path == _addressesPath
            ? response.future
            : null,
      );
      await _mount(tester, harness, const AddressFormPage());
      await _fill(tester);
      await tester.tap(find.byKey(const Key('save-address')));
      await tester.pump();
      expect(_mutations(harness), hasLength(1));
      expect(await harness.auth.signOut(), isTrue);
      await tester.pumpAndSettle();
      await harness.signIn(userId: 102);
      await tester.pumpAndSettle();

      response.complete(
        customerJson({'data': customerAddressJson(id: 99)}, status: 201),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AddressFormPage), findsOneWidget);
      expect(_textField(tester, 'direccion').controller!.text, isEmpty);
      expect(
        _textField(tester, 'nombre_contacto').controller!.text,
        'Cliente 102 Prueba',
      );
      expect(
        harness.controller.addresses.any((address) => address.id == '99'),
        isFalse,
      );
      expect(_mutations(harness), hasLength(1));
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save-address')))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
