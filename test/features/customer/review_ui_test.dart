import 'dart:convert';

import 'package:cibermax_movil/app/app.dart';
import 'package:cibermax_movil/app/store/shop_controller.dart';
import 'package:cibermax_movil/app/store/shop_scope.dart';
import 'package:cibermax_movil/features/auth/data/repositories/api_auth_repository.dart';
import 'package:cibermax_movil/features/auth/domain/entities/auth_session.dart';
import 'package:cibermax_movil/features/auth/domain/repositories/session_storage.dart';
import 'package:cibermax_movil/features/auth/presentation/pages/login_page.dart';
import 'package:cibermax_movil/features/customer/data/api_customer_repository.dart';
import 'package:cibermax_movil/features/home/presentation/pages/home_page.dart';
import 'package:cibermax_movil/features/products/presentation/widgets/product_reviews.dart';
import 'package:cibermax_movil/features/products/presentation/pages/product_detail_page.dart';
import 'package:cibermax_movil/features/reviews/presentation/pages/my_reviews_page.dart';
import 'package:cibermax_movil/features/reviews/presentation/pages/review_form_page.dart';
import 'package:cibermax_movil/shared/widgets/account_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/customer_api_fixtures.dart';

// Real app/controllers/parsers; every API request uses these MockClients.
// Product IDs remain numeric and metadata contains a complete product, so
// editing from My reviews exercises productForReview and the Shop bridge.
class _ReviewApi {
  _ReviewApi({this.state = 'puede', this.signedIn = true}) {
    client = MockClient(_respond);
    authClient = MockClient((request) async {
      authRequests.add(request);
      if (request.method == 'GET' && request.url.path.endsWith('/perfil')) {
        expect(request.headers['Authorization'], 'Bearer $customerToken');
        return customerJson({'data': customerSessionBody()['usuario']});
      }
      if (request.method == 'POST' && request.url.path.endsWith('/logout')) {
        return http.Response('', 204);
      }
      unexpected.add('${request.method} ${request.url}');
      return customerJson({
        'message': 'Unexpected auth fixture request',
      }, status: 500);
    });
  }

  final bool signedIn;
  String state;
  Map<String, Object?>? mine;
  List<Map<String, Object?>> ownRows = [];
  List<Map<String, Object?>> publicRows = [
    _review(id: 201, comment: 'Reseña pública de otra persona.'),
  ];
  bool morePublic = false;
  bool moreOwn = false;
  bool rejectFields = false;
  bool failPublic = false;
  final requests = <http.Request>[];
  final authRequests = <http.Request>[];
  final unexpected = <String>[];
  final storage = MemorySessionStorage();
  late final MockClient client;
  late final MockClient authClient;

  static Map<String, Object?> _review({
    int id = 91,
    int productId = 7,
    int rating = 5,
    String comment = 'Mi reseña confirmada por el servidor.',
    bool active = true,
  }) {
    final value = customerReviewJson(
      id: id,
      productId: productId,
      rating: rating,
      comment: comment,
      active: active,
    );
    // Images are outside this suite; avoid even test-framework image requests.
    value['producto'] = {...value['producto'] as Map, 'imagen': null};
    return value;
  }

  Map<String, Object?> get product => {
    ...customerProductJson(),
    'nombre': 'Producto completo confirmado por API',
    'imagen': null,
    'imagenes': <Object?>[],
  };

  Map<String, Object?> get details {
    final value = customerDetailsJson(
      state: state,
      mine: mine,
      product: product,
    );
    final data = value['data']! as Map;
    final summary = data['resenas']! as Map;
    final count = publicRows.length + (morePublic ? 1 : 0);
    summary['cantidad'] = count;
    summary['promedio'] = count == 0 ? null : 5;
    summary['distribucion'] = {'5': count, '4': 0, '3': 0, '2': 0, '1': 0};
    return value;
  }

  List<http.Request> get writes =>
      requests.where((r) => r.method != 'GET').toList();
  List<http.Request> get detailRequests => requests
      .where((r) => r.url.path == '/api/v1/tienda/productos/producto-prueba')
      .toList();

  Future<http.Response> _respond(http.Request request) async {
    requests.add(request);
    expect(request.url.origin, customerApiBase.origin);
    if (request.url.path.contains('/cliente/')) {
      expect(request.headers['Authorization'], 'Bearer $customerToken');
    }
    final path = request.url.path;
    if (request.method == 'GET') {
      switch (path) {
        case '/api/v1/cliente/direcciones':
          return customerJson({'data': <Object?>[]});
        case '/api/v1/cliente/favoritos':
          return customerJson(customerPage([]));
        case '/api/v1/cliente/resenas':
          if (request.url.queryParameters['page'] == '2') {
            return customerJson(
              customerPage([
                _review(
                  id: 92,
                  productId: 8,
                  comment: 'Mi reseña de la segunda página.',
                ),
              ]),
            );
          }
          return customerJson(
            customerPage(
              ownRows,
              next: moreOwn
                  ? customerApiBase.resolve('cliente/resenas?page=2').toString()
                  : null,
              total: ownRows.length + (moreOwn ? 1 : 0),
            ),
          );
        case '/api/v1/tienda/productos/producto-prueba':
          expect(
            request.headers['Authorization'],
            signedIn ? 'Bearer $customerToken' : isNull,
          );
          return customerJson(details);
        case '/api/v1/tienda/productos/producto-prueba/resenas':
          expect(request.headers['Authorization'], isNull);
          if (failPublic) {
            return customerJson({
              'message': 'No se pudieron cargar las reseñas.',
            }, status: 503);
          }
          if (request.url.queryParameters['page'] == '2') {
            return customerJson(
              customerPage([
                _review(
                  id: 202,
                  comment: 'Reseña pública de la segunda página.',
                ),
              ]),
            );
          }
          return customerJson(
            customerPage(
              publicRows,
              next: morePublic
                  ? customerApiBase
                        .resolve(
                          'tienda/productos/producto-prueba/resenas?page=2',
                        )
                        .toString()
                  : null,
              total: publicRows.length + (morePublic ? 1 : 0),
            ),
          );
      }
    }
    if (path == '/api/v1/cliente/productos/producto-prueba/resenas' &&
        (request.method == 'POST' || request.method == 'PUT')) {
      if (rejectFields) {
        return customerJson({
          'message': 'Revisa los campos indicados.',
          'errors': {
            'valoracion': ['Valoración rechazada por el servidor.'],
            'comentario': ['Comentario rechazado por el servidor.'],
          },
        }, status: 422);
      }
      final body = jsonDecode(request.body) as Map;
      mine = _review(
        rating: body['valoracion'] as int,
        comment: body['comentario'] as String,
      );
      state = 'publicada';
      ownRows = [mine!];
      publicRows = [mine!];
      return customerJson({
        'data': mine,
      }, status: request.method == 'POST' ? 201 : 200);
    }
    if (path == '/api/v1/cliente/resenas/91' && request.method == 'DELETE') {
      mine = null;
      ownRows = [];
      publicRows = [];
      state = 'puede';
      return http.Response('', 204);
    }
    unexpected.add('${request.method} ${request.url}');
    return customerJson({
      'message': 'Unexpected customer fixture request',
    }, status: 500);
  }

  Future<BuildContext> start(WidgetTester tester) async {
    if (signedIn) {
      await storage.write(AuthSession.fromJson(customerSessionBody()));
    }
    await tester.pumpWidget(
      CibermaxApp(
        customerRepository: ApiCustomerRepository(
          client: client,
          base: customerApiBase,
        ),
        authRepository: ApiAuthRepository(
          client: authClient,
          endpoint: customerApiBase.resolve('auth/registro'),
        ),
        sessionStorage: storage,
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(HomePage));
    expect(ShopScope.of(context).customer!.authenticated, signedIn);
    expect(
      authRequests.where((r) => r.url.path.endsWith('/perfil')),
      signedIn ? hasLength(1) : isEmpty,
    );
    return context;
  }

  void close() {
    client.close();
    authClient.close();
  }
}

Future<ShopController> _openPage(
  WidgetTester tester,
  _ReviewApi api,
  Widget page,
) async {
  final context = await api.start(tester);
  final shop = ShopScope.of(context);
  // The route intentionally stays open until the user acts in the test.
  openShopPage<void>(context, page);
  await tester.pumpAndSettle();
  return shop;
}

Widget _productSection() => Scaffold(
  body: ListView(
    padding: const EdgeInsets.all(20),
    children: [ProductReviews(product: customerProduct())],
  ),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late _ReviewApi api;

  setUp(() => api = _ReviewApi());
  tearDown(() {
    expect(
      api.unexpected,
      isEmpty,
      reason: 'All HTTP must be served by explicit fixtures.',
    );
    api.close();
  });

  testWidgets(
    'eligible customer creates a review from the full product detail',
    (tester) async {
      await _openPage(
        tester,
        api,
        ProductDetailPage(product: customerProduct()),
      );
      final scrollable = find
          .descendant(
            of: find.byKey(const Key('detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Escribir reseña'),
        250,
        scrollable: scrollable,
        maxScrolls: 30,
      );
      await _tap(tester, find.text('Escribir reseña'));
      expect(find.byType(ReviewFormPage), findsOneWidget);
      await _tap(tester, find.byTooltip('5 estrellas'));
      await tester.enterText(
        find.byKey(const Key('review-comment')),
        'Un producto que funciona muy bien.',
      );
      await _tap(tester, find.byKey(const Key('save-review')));
      expect(find.byType(ReviewFormPage), findsNothing);
      expect(api.writes.single.method, 'POST');
      expect(
        api.writes.single.headers['Authorization'],
        'Bearer $customerToken',
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final state in [
    'puede',
    'sin_compra',
    'publicada',
    'retirada',
    'invitado',
  ]) {
    testWidgets('remote product reviews honor server state $state', (
      tester,
    ) async {
      api.close();
      api = _ReviewApi(state: state, signedIn: state != 'invitado');
      if (state == 'publicada' || state == 'retirada') {
        api.mine = _ReviewApi._review();
        api.ownRows = [api.mine!];
      }
      final shop = await _openPage(tester, api, _productSection());
      expect(
        shop.orders,
        isEmpty,
        reason: 'Eligibility comes from API metadata, without local orders.',
      );
      expect(find.text('Reseña pública de otra persona.'), findsOneWidget);
      expect(
        find.text('Escribir reseña'),
        state == 'puede' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Editar mi reseña'),
        state == 'publicada' ? findsOneWidget : findsNothing,
      );
      if (state == 'sin_compra') {
        expect(
          find.text('Podrás opinar cuando compres y recibas este producto.'),
          findsOneWidget,
        );
      }
      if (state == 'retirada') {
        expect(
          find.text('Tu reseña fue retirada por moderación.'),
          findsOneWidget,
        );
        expect(
          find.text('Mi reseña confirmada por el servidor.'),
          findsNothing,
        );
      }
      if (state == 'invitado') {
        expect(find.text('Inicia sesión para opinar.'), findsOneWidget);
        await _tap(tester, find.text('Iniciar sesión'));
        expect(find.byType(LoginPage), findsOneWidget);
        expect(
          api.requests.where((r) => r.url.path.contains('/cliente/')),
          isEmpty,
        );
      }
      expect(api.writes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final editing in [false, true]) {
    testWidgets(
      'remote ${editing ? 'edit' : 'create'} requires 10 characters and shows HTTP 422 inline',
      (tester) async {
        if (editing) {
          api.state = 'publicada';
          api.mine = _ReviewApi._review(
            rating: 2,
            comment: 'Opinión autoritativa de metadatos.',
          );
          api.ownRows = [
            _ReviewApi._review(
              rating: 3,
              comment: 'Versión antigua en listado privado.',
            ),
          ];
        }
        final shop = await _openPage(
          tester,
          api,
          editing ? const MyReviewsPage() : _productSection(),
        );
        await _tap(
          tester,
          editing
              ? find.byTooltip('Editar reseña de Producto de prueba')
              : find.text('Escribir reseña'),
        );
        expect(find.byType(ReviewFormPage), findsOneWidget);
        final form = tester.widget<ReviewFormPage>(find.byType(ReviewFormPage));
        if (editing) {
          expect(form.product.id, '7');
          expect(form.product.name, 'Producto completo confirmado por API');
          expect(form.product.slug, 'producto-prueba');
          expect(form.product.priceCents, 85000);
          expect(form.product.stock, 5);
          expect(form.product.specifications['Garantía'], '12');
          expect(
            tester
                .widget<TextFormField>(find.byKey(const Key('review-comment')))
                .controller!
                .text,
            'Opinión autoritativa de metadatos.',
          );
          expect(shop.reviewFor('7')!.rating, 2);
        }
        await _tap(tester, find.byTooltip('4 estrellas'));
        await tester.enterText(
          find.byKey(const Key('review-comment')),
          '123456789',
        );
        await _tap(tester, find.byKey(const Key('save-review')));
        expect(find.text('Escribe al menos 10 caracteres.'), findsOneWidget);
        expect(api.writes, isEmpty);

        api.rejectFields = true;
        await tester.enterText(
          find.byKey(const Key('review-comment')),
          '1234567890',
        );
        await _tap(tester, find.byKey(const Key('save-review')));
        expect(
          find.descendant(
            of: find.byType(ReviewFormPage),
            matching: find.text('Valoración rechazada por el servidor.'),
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextFormField>(find.byKey(const Key('review-comment')))
              .forceErrorText,
          'Comentario rechazado por el servidor.',
        );
        expect(
          find.text('Comentario rechazado por el servidor.'),
          findsOneWidget,
        );
        expect(api.writes, hasLength(1));
        expect(api.writes.single.method, editing ? 'PUT' : 'POST');
        expect(jsonDecode(api.writes.single.body), {
          'valoracion': 4,
          'comentario': '1234567890',
        });

        api.rejectFields = false;
        await _tap(tester, find.byTooltip('5 estrellas'));
        await tester.enterText(
          find.byKey(const Key('review-comment')),
          '  1234567890  ',
        );
        await _tap(tester, find.byKey(const Key('save-review')));
        expect(find.byType(ReviewFormPage), findsNothing);
        expect(api.writes, hasLength(2));
        expect(api.writes.last.method, editing ? 'PUT' : 'POST');
        expect(
          api.writes.last.url.path,
          '/api/v1/cliente/productos/producto-prueba/resenas',
        );
        expect(jsonDecode(api.writes.last.body), {
          'valoracion': 5,
          'comentario': '1234567890',
        });
        expect(shop.reviewFor('7')!.comment, '1234567890');
        expect(shop.reviewFor('7')!.rating, 5);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final state in ['sin_compra', 'retirada']) {
    testWidgets('direct remote form cannot bypass server state $state', (
      tester,
    ) async {
      api.state = state;
      await _openPage(tester, api, ReviewFormPage(product: customerProduct()));
      expect(find.byKey(const Key('save-review')), findsNothing);
      expect(find.byKey(const Key('review-comment')), findsNothing);
      expect(api.writes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final fromMyReviews in [false, true]) {
    testWidgets(
      'deletion from ${fromMyReviews ? 'My reviews' : 'product'} waits for confirmation',
      (tester) async {
        api.state = 'publicada';
        api.mine = _ReviewApi._review();
        api.ownRows = [api.mine!];
        final shop = await _openPage(
          tester,
          api,
          fromMyReviews ? const MyReviewsPage() : _productSection(),
        );
        final deleteButton = fromMyReviews
            ? find.byTooltip('Eliminar reseña de Producto de prueba')
            : find.widgetWithText(TextButton, 'Eliminar');
        await _tap(tester, deleteButton);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(api.writes, isEmpty);
        await _tap(tester, find.text('Cancelar'));
        expect(shop.reviews, hasLength(1));
        expect(api.writes, isEmpty);
        await _tap(tester, deleteButton);
        await _tap(
          tester,
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Eliminar'),
          ),
        );
        expect(api.writes, hasLength(1));
        expect(api.writes.single.method, 'DELETE');
        expect(api.writes.single.url.path, '/api/v1/cliente/resenas/91');
        expect(shop.reviews, isEmpty);
        expect(shop.reviewFor('7'), isNull);
        expect(
          find.text(
            fromMyReviews ? 'Todavía no escribiste reseñas' : 'Escribir reseña',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('inactive product in My reviews has no product or edit action', (
    tester,
  ) async {
    api.ownRows = [_ReviewApi._review(active: false)];
    await _openPage(tester, api, const MyReviewsPage());
    expect(find.text('Producto no disponible'), findsOneWidget);
    expect(find.text('Ver producto'), findsNothing);
    expect(find.byTooltip('Editar reseña de Producto de prueba'), findsNothing);
    expect(
      find.byTooltip('Eliminar reseña de Producto de prueba'),
      findsOneWidget,
    );
    expect(api.detailRequests, isEmpty);
    expect(api.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('public reviews append the next HTTP page using Cargar más', (
    tester,
  ) async {
    api.morePublic = true;
    final shop = await _openPage(tester, api, _productSection());
    expect(find.text('2 reseñas'), findsOneWidget);
    await _tap(tester, find.text('Cargar más'));
    expect(find.text('Reseña pública de otra persona.'), findsOneWidget);
    expect(find.text('Reseña pública de la segunda página.'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
    expect(shop.customer!.reviewState('7').reviews, hasLength(2));
    expect(
      api.requests.where(
        (r) =>
            r.url.path.endsWith('/producto-prueba/resenas') &&
            r.url.queryParameters['page'] == '2',
      ),
      hasLength(1),
    );
    expect(api.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My reviews append the next authenticated HTTP page', (
    tester,
  ) async {
    api.ownRows = [_ReviewApi._review()];
    api.moreOwn = true;
    final shop = await _openPage(tester, api, const MyReviewsPage());
    await _tap(tester, find.text('Cargar más'));
    expect(find.text('Mi reseña confirmada por el servidor.'), findsOneWidget);
    expect(find.text('Mi reseña de la segunda página.'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
    expect(shop.customer!.reviews, hasLength(2));
    expect(
      api.requests.where(
        (r) =>
            r.url.path == '/api/v1/cliente/resenas' &&
            r.url.queryParameters['page'] == '2',
      ),
      hasLength(1),
    );
    expect(api.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest My reviews offers LoginPage without private HTTP', (
    tester,
  ) async {
    api.close();
    api = _ReviewApi(state: 'invitado', signedIn: false);
    await _openPage(tester, api, const MyReviewsPage());
    expect(find.text('Inicia sesión para continuar'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    await _tap(tester, find.text('Iniciar sesión'));
    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      api.requests.where((r) => r.url.path.contains('/cliente/')),
      isEmpty,
    );
    expect(api.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('public HTTP error offers retry and keeps the form unavailable', (
    tester,
  ) async {
    api.failPublic = true;
    await _openPage(tester, api, _productSection());
    expect(find.text('No se pudieron cargar las reseñas.'), findsOneWidget);
    expect(find.text('Escribir reseña'), findsNothing);
    api.failPublic = false;
    await _tap(tester, find.text('Reintentar'));
    expect(find.text('Reseña pública de otra persona.'), findsOneWidget);
    expect(find.text('Escribir reseña'), findsOneWidget);
    expect(api.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'null average with zero reviews is an empty state, not zero stars',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        api.publicRows = [];
        await _openPage(tester, api, _productSection());
        expect(find.text('Todavía no hay reseñas publicadas.'), findsOneWidget);
        expect(
          {
            'zeroAverage': find.text('0,0').evaluate().length,
            'zeroStarRating': find
                .bySemanticsLabel(RegExp(r'0[.,]0 de 5 estrellas'))
                .evaluate()
                .length,
          },
          {'zeroAverage': 0, 'zeroStarRating': 0},
          reason: 'A null API average must not appear as a zero rating.',
        );
        expect(api.writes, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
