import 'dart:async';
import 'dart:convert';

import 'package:cibermax_movil/features/customer/data/api_customer_repository.dart';
import 'package:cibermax_movil/features/customer/domain/customer_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/customer_api_fixtures.dart';

void main() {
  late MockClient client;
  late ApiCustomerRepository repository;
  late FutureOr<http.Response> Function(http.Request) respond;
  late List<http.Request> requests;

  setUp(() {
    requests = [];
    respond = (request) =>
        throw StateError('Unexpected request: ${request.url}');
    client = MockClient((request) async {
      requests.add(request);
      return respond(request);
    });
    repository = ApiCustomerRepository(client: client, base: customerApiBase);
  });
  tearDown(() => client.close());

  void expectPrivate(http.Request request, String method, String path) {
    expect(request.method, method);
    expect(request.url, customerApiBase.resolve(path));
    expect(request.headers['Accept'], 'application/json');
    expect(request.headers['Content-Type'], startsWith('application/json'));
    expect(request.headers['Authorization'], 'Bearer $customerToken');
    expect(request.followRedirects, isFalse);
    expect(request.url.queryParameters, isNot(contains('id_cliente')));
    expect(
      request.headers.keys.map((key) => key.toLowerCase()),
      isNot(contains('id_cliente')),
    );
    if (request.body.isNotEmpty) {
      expect(jsonDecode(request.body) as Map, isNot(contains('id_cliente')));
    }
  }

  test('addresses authenticate using only the token and parse coverage and primary', () async {
    respond = (_) => customerJson({
      'data': [
        customerAddressJson(),
        customerAddressJson(
          id: 12,
          primary: false,
          coverage: false,
          shipping: null,
        ),
      ],
    });
    final addresses = await repository.addresses(customerToken);
    expectPrivate(requests.single, 'GET', 'cliente/direcciones');
    final primary = addresses.first;
    expect(primary.id, '11');
    expect(primary.isPrimary, isTrue);
    expect(primary.hasCoverage, isTrue);
    expect(primary.shippingCents, 850);
    expect(primary.ubigeo, '120101');
    expect(primary.contactName, 'Contacto de prueba');
    expect(primary.contactPhone, '900000001');
    expect(primary.reference, 'Puerta azul');
    expect(primary.deliveryTime, '24 horas');
    expect(addresses.last.isPrimary, isFalse);
    expect(addresses.last.hasCoverage, isFalse);
    expect(addresses.last.shippingCents, isNull);
  });

  test('address GET, POST and PUT use resource IDs and the contact/reference JSON contract', () async {
    respond = (_) => customerJson({'data': customerAddressJson()}, status: 201);
    await repository.address(customerToken, '11');
    await repository.saveAddress(customerToken, customerAddressInput);
    await repository.saveAddress(customerToken, customerAddressInput, id: '11');
    expectPrivate(requests[0], 'GET', 'cliente/direcciones/11');
    expectPrivate(requests[1], 'POST', 'cliente/direcciones');
    expectPrivate(requests[2], 'PUT', 'cliente/direcciones/11');
    for (final request in requests.skip(1)) {
      expect(jsonDecode(request.body), {
        'direccion': 'Av. Prueba 123',
        'ubigeo': '120101',
        'nombre_contacto': 'Contacto de prueba',
        'telefono_contacto': '900000001',
        'referencia': 'Puerta azul',
      });
    }
  });

  test('blank and absent address references serialize as null', () {
    for (final reference in [null, '', '   ']) {
      final input = AddressInput(
        street: 'Prueba',
        ubigeo: '120101',
        contactName: 'Contacto',
        contactPhone: '900000001',
        reference: reference,
      );
      expect(input.toJson()['referencia'], isNull);
    }
  });

  test('void mutations accept 204 with empty or non-JSON bodies', () async {
    for (final body in ['', '<not-json>']) {
      requests.clear();
      respond = (_) => http.Response(body, 204);
      await repository.makePrimary(customerToken, '11');
      await repository.deleteAddress(customerToken, '11');
      await repository.deleteReview(customerToken, '91');
      await repository.acceptLegalDocuments(customerToken);
      expectPrivate(requests[0], 'PATCH', 'cliente/direcciones/11/principal');
      expectPrivate(requests[1], 'DELETE', 'cliente/direcciones/11');
      expectPrivate(requests[2], 'DELETE', 'cliente/resenas/91');
      expectPrivate(requests[3], 'POST', 'cliente/documentos/aceptar');
      expect(jsonDecode(requests[3].body), {'acepta_terminos': true});
    }
  });

  test(
    'delivery areas are public and convert decimal shipping into cents',
    () async {
      respond = (_) => customerJson({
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
              'costo': 10,
              'plazo': null,
            },
          ],
        },
      });
      final areas = await repository.deliveryAreas();
      expect(requests.single.url, customerApiBase.resolve('tienda'));
      expect(requests.single.headers['Authorization'], isNull);
      expect(areas.map((area) => area.costCents), [850, 1000]);
      expect(areas.first.ubigeo, '120101');
      expect(areas.first.deliveryTime, '24 horas');
    },
  );

  test('money conversion uses decimal rounding without floating-point multiplication', () {
    for (final entry in <Object, int>{
      850: 85000,
      '0': 0,
      '0.1': 10,
      '0.29': 29,
      '19.994': 1999,
      '19.995': 2000,
      '99999999.99': 9999999999,
    }.entries) {
      expect(moneyCents(entry.key), entry.value, reason: '${entry.key}');
    }
    for (final value in [null, '-1', 'NaN', 'S/ 8.50', '1,50']) {
      expect(() => moneyCents(value), throwsFormatException);
    }
  });

  test(
    'favorites parse prices, stock, previous price, images and page metadata',
    () async {
      respond = (request) => customerJson(
        customerPage(
          [
            customerProductJson(price: '850.29', previousPrice: '900.00'),
            customerProductJson(id: 8, price: 850, previousPrice: 800),
          ],
          next: request.url.queryParameters['page'] == '2'
              ? null
              : '?page=2&por_pagina=100',
          total: 3,
        ),
      );
      final page = await repository.favorites(customerToken);
      expectPrivate(requests.single, 'GET', 'cliente/favoritos?por_pagina=100');
      expect(page.total, 3);
      expect(
        page.next,
        customerApiBase.resolve('cliente/favoritos?page=2&por_pagina=100'),
      );
      expect(page.items.first.priceCents, 85029);
      expect(page.items.first.oldPriceCents, 90000);
      expect(page.items.last.oldPriceCents, isNull);
      expect(page.items.first.stock, 5);
      expect(page.items.first.imageUrls, [
        'https://images.example.test/main.jpg',
        'https://images.example.test/detail.jpg',
      ]);
      expect(page.items.first.specifications['Garantía'], '12');
      final next = await repository.favorites(customerToken, next: page.next);
      expect(requests.last.url, page.next);
      expect(next.items, hasLength(2));
    },
  );

  test(
    'POST favorite 409 means selected true and sends only id_producto',
    () async {
      respond = (_) =>
          customerJson({'message': 'El favorito ya existe.'}, status: 409);
      final result = await repository.setFavorite(customerToken, '7', true);
      expectPrivate(requests.single, 'POST', 'cliente/favoritos');
      expect(jsonDecode(requests.single.body), {'id_producto': 7});
      expect(result.selected, isTrue);
      expect(result.count, -1);
      expect(requests, hasLength(1));
    },
  );

  test(
    'favorite DELETE uses the resource path and 409 is not swallowed',
    () async {
      respond = (_) => customerJson({
        'data': {'favorito': false, 'cantidad': 2},
      });
      final result = await repository.setFavorite(customerToken, '7', false);
      expectPrivate(requests.single, 'DELETE', 'cliente/favoritos/7');
      expect(requests.single.body, isEmpty);
      expect(result.selected, isFalse);
      expect(result.count, 2);
      respond = (_) => customerJson({'message': 'Conflicto'}, status: 409);
      await expectLater(
        repository.setFavorite(customerToken, '7', false),
        throwsA(
          isA<CustomerApiFailure>().having((e) => e.statusCode, 'status', 409),
        ),
      );
    },
  );

  final unsafePages = [
    'https://foreign.example.test/api/v1/cliente/favoritos?page=2',
    '//foreign.example.test/api/v1/cliente/favoritos?page=2',
    'http://customer.example.test/api/v1/cliente/favoritos?page=2',
    'https://customer.example.test:444/api/v1/cliente/favoritos?page=2',
    'https://intruder@customer.example.test/api/v1/cliente/favoritos?page=2',
    'https://customer.example.test/api/v1/cliente/direcciones?page=2',
  ];
  for (final unsafe in unsafePages) {
    test(
      'rejects unsafe favorites next link without forwarding Bearer: $unsafe',
      () async {
        respond = (_) => customerJson(customerPage([], next: unsafe));
        await expectLater(
          repository.favorites(customerToken),
          throwsA(isA<CustomerApiFailure>()),
        );
        expect(requests, hasLength(1));
        expect(requests.single.url.origin, customerApiBase.origin);
        requests.clear();
        await expectLater(
          repository.favorites(
            customerToken,
            next: customerApiBase.resolve(unsafe),
          ),
          throwsA(isA<CustomerApiFailure>()),
        );
        expect(requests, isEmpty);
      },
    );
  }

  test('private and public review pagination also reject foreign origins before sending', () async {
    final unsafe = Uri.parse(
      'https://foreign.example.test/api/v1/cliente/resenas?page=2',
    );
    await expectLater(
      repository.myReviews(customerToken, next: unsafe),
      throwsA(isA<CustomerApiFailure>()),
    );
    await expectLater(
      repository.productReviews(customerProduct(), next: unsafe),
      throwsA(isA<CustomerApiFailure>()),
    );
    expect(requests, isEmpty);
  });

  test('rejects a next link pointing to the current page', () async {
    final current = customerApiBase.resolve('cliente/favoritos?page=2');
    respond = (_) => customerJson(customerPage([], next: current.toString()));
    await expectLater(
      repository.favorites(customerToken, next: current),
      throwsA(isA<CustomerApiFailure>()),
    );
    expect(requests, hasLength(1));
  });

  test(
    'redirects cannot forward the private token to a different origin',
    () async {
      respond = (_) => http.Response(
        '',
        302,
        headers: {'location': 'https://foreign.example.test/steal'},
      );
      await expectLater(
        repository.addresses(customerToken),
        throwsA(
          isA<CustomerApiFailure>().having((e) => e.statusCode, 'status', 302),
        ),
      );
      expect(requests, hasLength(1));
      expect(requests.single.followRedirects, isFalse);
    },
  );

  test(
    'product details use the backend product and allow null average for guests',
    () async {
      respond = (_) => customerJson(
        customerDetailsJson(
          state: 'invitado',
          product: customerProductJson(price: 850),
        ),
      );
      final details = await repository.productDetails(customerProduct());
      expect(
        requests.single.url,
        customerApiBase.resolve('tienda/productos/producto-prueba'),
      );
      expect(requests.single.headers['Authorization'], isNull);
      expect(details.product.stock, 5);
      expect(details.product.priceCents, 85000);
      expect(details.product.slug, 'producto-prueba');
      expect(details.summary.state, 'invitado');
      expect(details.summary.canReview, isFalse);
      expect(details.summary.average, 0);
      expect(details.summary.distribution, {1: 0, 2: 0, 3: 0, 4: 0, 5: 0});
    },
  );

  test('authenticated details preserve eligibility and own review supplied by backend', () async {
    respond = (_) => customerJson(
      customerDetailsJson(state: 'publicada', mine: customerReviewJson()),
    );
    final details = await repository.productDetails(
      customerProduct(),
      token: customerToken,
    );
    expectPrivate(requests.single, 'GET', 'tienda/productos/producto-prueba');
    expect(details.summary.state, 'publicada');
    expect(details.summary.mine!.id, '91');
    expect(details.summary.mine!.productId, '7');
    expect(details.summary.count, 1);
    expect(details.summary.distribution[5], 1);
  });

  test('invalid product ID without a slug fails before any request', () async {
    final product = customerProduct(id: '../private', slug: null);
    await expectLater(
      repository.productDetails(product),
      throwsA(isA<CustomerApiFailure>()),
    );
    await expectLater(
      repository.productReviews(product),
      throwsA(isA<CustomerApiFailure>()),
    );
    await expectLater(
      repository.saveReview(customerToken, product, 5, 'Excelente producto'),
      throwsA(isA<CustomerApiFailure>()),
    );
    expect(requests, isEmpty);
  });

  test(
    'public review pages never include auth and retain product context',
    () async {
      respond = (request) => customerJson(
        customerPage(
          [
            customerReviewJson(
              id: request.url.queryParameters['page'] == '2' ? 92 : 91,
            )..remove('producto'),
          ],
          next: request.url.hasQuery ? null : '?page=2',
          total: 2,
        ),
      );
      final first = await repository.productReviews(customerProduct());
      final second = await repository.productReviews(
        customerProduct(),
        next: first.next,
      );
      expect(first.items.single.productId, '7');
      expect(first.items.single.productSlug, 'producto-prueba');
      expect(first.items.single.author, 'Cliente de prueba');
      expect(first.items.single.createdAt, DateTime.utc(2026, 11, 1, 12));
      expect(second.items.single.id, '92');
      expect(second.next, isNull);
      expect(first.total, 2);
      for (final request in requests) {
        expect(request.headers['Authorization'], isNull);
        expect(request.method, 'GET');
      }
    },
  );

  test(
    'my reviews paginate privately and preserve inactive product metadata',
    () async {
      respond = (request) => customerJson(
        customerPage(
          [
            customerReviewJson(
              id: request.url.hasQuery ? 92 : 91,
              active: false,
            ),
          ],
          next: request.url.hasQuery ? null : '?page=2',
          total: 2,
        ),
      );
      final first = await repository.myReviews(customerToken);
      final second = await repository.myReviews(
        customerToken,
        next: first.next,
      );
      expectPrivate(requests.first, 'GET', 'cliente/resenas');
      expectPrivate(requests.last, 'GET', 'cliente/resenas?page=2');
      expect(first.items.single.productActive, isFalse);
      expect(
        first.items.single.productImage,
        'https://images.example.test/main.jpg',
      );
      expect(second.items.single.id, '92');
      expect(second.next, isNull);
    },
  );

  test(
    'review POST and PUT trim comments and send only rating and comment',
    () async {
      respond = (_) =>
          customerJson({'data': customerReviewJson()}, status: 201);
      for (final editing in [false, true]) {
        final review = await repository.saveReview(
          customerToken,
          customerProduct(),
          5,
          '  Excelente producto  ',
          editing: editing,
        );
        expectPrivate(
          requests.last,
          editing ? 'PUT' : 'POST',
          'cliente/productos/producto-prueba/resenas',
        );
        expect(jsonDecode(requests.last.body), {
          'valoracion': 5,
          'comentario': 'Excelente producto',
        });
        expect(review.id, '91');
        expect(review.productSlug, 'producto-prueba');
      }
    },
  );

  test(
    'legal document bodies and pending-documents 403 are preserved',
    () async {
      respond = (_) => customerJson({
        'data': {
          'pendientes': [
            {'cuerpo': 'Términos de prueba'},
          ],
        },
      });
      final documents = await repository.legalDocuments(customerToken);
      expectPrivate(requests.single, 'GET', 'cliente/documentos');
      expect(documents.single.body, 'Términos de prueba');
      respond = (_) => customerJson({
        'message': 'Acepta los documentos',
        'documentos_pendientes': ['terminos'],
      }, status: 403);
      await expectLater(
        repository.addresses(customerToken),
        throwsA(
          isA<CustomerApiFailure>()
              .having((e) => e.statusCode, 'status', 403)
              .having((e) => e.documentsPending, 'documentsPending', isTrue),
        ),
      );
    },
  );

  test(
    '401 and field validation remain typed failures without retries',
    () async {
      respond = (_) => http.Response('<html>proxy</html>', 401);
      await expectLater(
        repository.addresses(customerToken),
        throwsA(
          isA<CustomerApiFailure>()
              .having((e) => e.statusCode, 'status', 401)
              .having((e) => e.message, 'message', isNot(contains('<html>'))),
        ),
      );
      respond = (_) => customerJson({
        'message': 'Validación',
        'errors': {
          'comentario': ['Mínimo 10 caracteres'],
          'valoracion': 'Entre 1 y 5',
        },
      }, status: 422);
      await expectLater(
        repository.saveReview(customerToken, customerProduct(), 0, 'corto'),
        throwsA(
          isA<CustomerApiFailure>().having((e) => e.fields, 'fields', {
            'comentario': 'Mínimo 10 caracteres',
            'valoracion': 'Entre 1 y 5',
          }),
        ),
      );
      expect(requests, hasLength(2));
    },
  );

  for (final retry in <String?>['17', null, 'invalid', '0', '-1']) {
    test('429 Retry-After $retry is typed and defaults safely', () async {
      respond = (_) => customerJson(
        {},
        status: 429,
        headers: retry == null ? const {} : {'retry-after': retry},
      );
      await expectLater(
        repository.addresses(customerToken),
        throwsA(
          isA<CustomerApiFailure>()
              .having((e) => e.statusCode, 'status', 429)
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                Duration(seconds: retry == '17' ? 17 : 60),
              ),
        ),
      );
      expect(requests, hasLength(1));
    });
  }

  test(
    'timeout and network failures are typed and never repeat a mutation',
    () async {
      respond = (_) => Completer<http.Response>().future;
      final fast = ApiCustomerRepository(
        client: client,
        base: customerApiBase,
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(
        fast.saveAddress(customerToken, customerAddressInput),
        throwsA(isA<CustomerApiFailure>()),
      );
      expect(requests, hasLength(1));
      respond = (_) => throw http.ClientException('mock transport unavailable');
      await expectLater(
        repository.saveReview(
          customerToken,
          customerProduct(),
          5,
          'Excelente producto',
        ),
        throwsA(isA<CustomerApiFailure>()),
      );
      expect(requests, hasLength(2));
    },
  );

  group('malformed success data is a typed failure', () {
    test('address object missing required contact fields', () async {
      respond = (_) => customerJson({
        'data': [
          {'id_direccion_envio': 11},
        ],
      });
      await expectLater(
        repository.addresses(customerToken),
        throwsA(isA<CustomerApiFailure>()),
      );
    });
    test('favorites list containing a non-object', () async {
      respond = (_) => customerJson(customerPage([42]));
      await expectLater(
        repository.favorites(customerToken),
        throwsA(isA<CustomerApiFailure>()),
      );
    });
    test('review with a non-numeric rating', () async {
      respond = (_) => customerJson(
        customerPage([customerReviewJson()..['valoracion'] = 'five']),
      );
      await expectLater(
        repository.myReviews(customerToken),
        throwsA(isA<CustomerApiFailure>()),
      );
    });
    test('product details missing required data.producto', () async {
      final body = customerDetailsJson();
      (body['data'] as Map).remove('producto');
      respond = (_) => customerJson(body);
      await expectLater(
        repository.productDetails(customerProduct()),
        throwsA(isA<CustomerApiFailure>()),
      );
    });
    test('invalid decimal price', () async {
      respond = (_) =>
          customerJson(customerPage([customerProductJson(price: 'invalid')]));
      await expectLater(
        repository.favorites(customerToken),
        throwsA(isA<CustomerApiFailure>()),
      );
    });
  });
}
