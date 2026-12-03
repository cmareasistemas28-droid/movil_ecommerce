import 'dart:async';
import 'dart:convert';

import 'package:cibermax_movil/features/customer/domain/customer_models.dart';
import 'package:cibermax_movil/features/reviews/domain/entities/customer_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../support/customer_api_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<CustomerHarness> open({
    CustomerResponse? respond,
    bool signedIn = true,
  }) async {
    final harness = await CustomerHarness.create(
      respond: respond,
      signedIn: signedIn,
    );
    addTearDown(harness.dispose);
    return harness;
  }

  CustomerReview reviewReference({bool active = true}) => CustomerReview(
    id: '91',
    productId: '7',
    productName: 'Producto de prueba',
    productSlug: 'producto-prueba',
    productActive: active,
    rating: 5,
    comment: 'Excelente producto de prueba',
    createdAt: DateTime.utc(2026, 11, 1),
  );

  TypeMatcher<CustomerApiFailure> status(int code) =>
      isA<CustomerApiFailure>().having((e) => e.statusCode, 'status', code);

  test(
    'guest cannot issue private reads or mutations but can load public content',
    () async {
      final harness = await open(signedIn: false);
      final controller = harness.controller;
      await controller.refreshAll();
      await controller.loadMoreReviews();
      expect(controller.authenticated, isFalse);
      expect(() => controller.requireSession(), throwsA(status(401)));
      final operations = <Future<Object?> Function()>[
        () => controller.saveAddress(customerAddressInput),
        () => controller.makePrimaryAddress('11'),
        () => controller.deleteAddress('11'),
        () => controller.selectAddress('11'),
        () => controller.toggleFavorite(customerProduct()),
        () => controller.saveReview(customerProduct(), 5, 'Excelente producto'),
        () => controller.deleteReview('7'),
        () => controller.productForReview(reviewReference()),
        controller.legalDocuments,
        controller.acceptLegalDocuments,
      ];
      for (final operation in operations) {
        await expectLater(
          Future<Object?>.sync(operation),
          throwsA(status(401)),
        );
      }
      expect(harness.requests, isEmpty);
      expect(harness.authRequests, isEmpty);
      await controller.loadDeliveryAreas();
      await controller.loadProductReviews(customerProduct());
      expect(harness.requests, hasLength(3));
      expect(
        harness.requests.every(
          (request) => request.url.path.contains('/tienda'),
        ),
        isTrue,
      );
      expect(
        harness.requests.every(
          (request) => request.headers['Authorization'] == null,
        ),
        isTrue,
      );
      expect(controller.deliveryAreas.single.costCents, 850);
      expect(controller.reviewState('7').summary, isNotNull);
    },
  );

  test(
    'login loads private data and logout clears all account and product caches',
    () async {
      final harness = await open();
      final controller = harness.controller;
      await controller.loadProductReviews(customerProduct());
      expect(controller.authenticated, isTrue);
      expect(controller.addresses.single.id, '11');
      expect(controller.selectedAddress!.id, '11');
      expect(controller.isFavorite('7'), isTrue);
      expect(controller.favoriteCount, 1);
      expect(controller.reviews.single.id, '91');
      expect(controller.detailedProduct('7'), isNotNull);
      final version = controller.sessionVersion;
      expect(await harness.auth.signOut(), isTrue);
      expect(controller.sessionVersion, greaterThan(version));
      expect(controller.authenticated, isFalse);
      expect(controller.user, isNull);
      expect(controller.addresses, isEmpty);
      expect(controller.selectedAddress, isNull);
      expect(controller.favoriteProducts, isEmpty);
      expect(controller.favoriteCount, 0);
      expect(controller.isFavorite('7'), isFalse);
      expect(controller.reviews, isEmpty);
      expect(controller.reviewsHasMore, isFalse);
      expect(controller.reviewState('7').summary, isNull);
      expect(controller.detailedProduct('7'), isNull);
      expect(controller.addressesError, isNull);
      expect(controller.favoritesError, isNull);
      expect(controller.reviewsError, isNull);
      expect(await harness.storage.read(), isNull);
    },
  );

  test('selection prefers a covered primary and rejects uncovered or unpriced addresses', () async {
    final harness = await open(
      respond: (request) {
        if (request.url.path.endsWith('/direcciones')) {
          return customerJson({
            'data': [
              customerAddressJson(id: 11, primary: true, coverage: false),
              customerAddressJson(id: 12, primary: false, shipping: null),
              customerAddressJson(id: 13, primary: false),
              customerAddressJson(id: 14, primary: true),
            ],
          });
        }
        return null;
      },
    );
    final controller = harness.controller;
    expect(controller.selectedAddress!.id, '14');
    for (final id in ['11', '12', 'unknown']) {
      await expectLater(
        controller.selectAddress(id),
        throwsA(isA<CustomerApiFailure>()),
      );
      expect(controller.selectedAddress!.id, '14');
    }
    await controller.selectAddress('13');
    await controller.refreshAddresses();
    expect(controller.selectedAddress!.id, '13');
  });

  test('address selection falls back to first covered priced address and then none', () async {
    var empty = false;
    final harness = await open(
      respond: (request) {
        if (request.url.path.endsWith('/direcciones')) {
          return customerJson({
            'data': empty
                ? []
                : [
                    customerAddressJson(id: 11, primary: true, coverage: false),
                    customerAddressJson(id: 12, primary: false),
                  ],
          });
        }
        return null;
      },
    );
    expect(harness.controller.selectedAddress!.id, '12');
    empty = true;
    await harness.controller.refreshAddresses();
    expect(harness.controller.selectedAddress, isNull);
  });

  test(
    'address save survives a failed follow-up read and never repeats POST',
    () async {
      var saved = false;
      final harness = await open(
        respond: (request) {
          if (request.method == 'POST' &&
              request.url.path.endsWith('/direcciones')) {
            saved = true;
            return customerJson({
              'data': customerAddressJson(id: 12),
            }, status: 201);
          }
          if (saved &&
              request.method == 'GET' &&
              request.url.path.endsWith('/direcciones')) {
            return customerJson({'message': 'No disponible'}, status: 503);
          }
          return null;
        },
      );
      final result = await harness.controller.saveAddress(customerAddressInput);
      expect(result.id, '12');
      expect(
        harness.controller.addresses.map((address) => address.id),
        contains('12'),
      );
      expect(harness.controller.addressesError!.statusCode, 503);
      expect(harness.controller.addressBusy, isFalse);
      expect(
        harness.requests.where((request) => request.method == 'POST'),
        hasLength(1),
      );
    },
  );

  test('primary and delete address use confirmed server state and reconcile selection', () async {
    var primaryId = 11;
    var deleted = false;
    final harness = await open(
      respond: (request) {
        if (request.method == 'PATCH') {
          primaryId = 12;
          return http.Response('', 204);
        }
        if (request.method == 'DELETE') {
          deleted = true;
          return http.Response('', 204);
        }
        if (request.url.path.endsWith('/direcciones')) {
          return customerJson({
            'data': [
              customerAddressJson(id: 11, primary: primaryId == 11),
              if (!deleted)
                customerAddressJson(id: 12, primary: primaryId == 12),
            ],
          });
        }
        return null;
      },
    );
    await harness.controller.makePrimaryAddress('12');
    expect(harness.controller.selectedAddress!.id, '12');
    expect(
      harness.controller.addresses
          .singleWhere((address) => address.id == '12')
          .isPrimary,
      isTrue,
    );
    await harness.controller.deleteAddress('12');
    expect(harness.controller.addresses.single.id, '11');
    expect(harness.controller.selectedAddress!.id, '11');
  });

  test(
    'favorite refresh follows all pages and removes duplicate product IDs',
    () async {
      final harness = await open(
        respond: (request) {
          if (request.url.path.endsWith('/favoritos')) {
            final second = request.url.queryParameters['page'] == '2';
            return customerJson(
              customerPage(
                [customerProductJson(), if (second) customerProductJson(id: 8)],
                next: second ? null : '?page=2',
                total: 2,
              ),
            );
          }
          return null;
        },
      );
      expect(harness.controller.favoriteProducts.map((product) => product.id), [
        '7',
        '8',
      ]);
      expect(harness.controller.favoriteCount, 2);
      expect(harness.controller.isFavorite('8'), isTrue);
      expect(
        harness.requests.where(
          (request) => request.url.path.endsWith('/favoritos'),
        ),
        hasLength(2),
      );
    },
  );

  for (final method in ['PUT', 'PATCH', 'DELETE']) {
    test(
      'address $method 404 refreshes a stale list without retrying mutation',
      () async {
        var missing = false;
        final harness = await open(
          respond: (request) {
            if (request.method == method) {
              missing = true;
              return customerJson({
                'message': 'Dirección no encontrada',
              }, status: 404);
            }
            if (missing && request.url.path.endsWith('/direcciones')) {
              return customerJson({'data': []});
            }
            return null;
          },
        );
        final controller = harness.controller;
        expect(controller.selectedAddress, isNotNull);
        final operation = switch (method) {
          'PUT' => controller.saveAddress(customerAddressInput, id: '11'),
          'PATCH' => controller.makePrimaryAddress('11'),
          _ => controller.deleteAddress('11'),
        };
        await expectLater(operation, throwsA(status(404)));
        expect(controller.addresses, isEmpty);
        expect(controller.selectedAddress, isNull);
        expect(controller.addressBusy, isFalse);
        expect(
          harness.requests.where((request) => request.method == method),
          hasLength(1),
        );
      },
    );
  }

  test(
    'favorite pagination cycle stops without committing a partial list',
    () async {
      final harness = await open(
        respond: (request) {
          if (request.url.path.endsWith('/favoritos')) {
            final page = int.parse(request.url.queryParameters['page'] ?? '1');
            return customerJson(
              customerPage(
                [customerProductJson(id: page)],
                next: page == 2 ? '?page=3' : '?page=2',
                total: 3,
              ),
            );
          }
          return null;
        },
      );
      expect(harness.controller.favoritesError, isA<CustomerApiFailure>());
      expect(harness.controller.favoriteProducts, isEmpty);
      expect(harness.controller.loadingFavorites, isFalse);
      expect(
        harness.requests.where(
          (request) => request.url.path.endsWith('/favoritos'),
        ),
        hasLength(3),
      );
    },
  );

  for (final public in [false, true]) {
    test(
      '${public ? 'public' : 'private'} review pagination cycle terminates and refresh resets it',
      () async {
        final path = public
            ? '/tienda/productos/producto-prueba/resenas'
            : '/cliente/resenas';
        final harness = await open(
          respond: (request) {
            if (request.url.path.endsWith(path)) {
              final page = int.parse(
                request.url.queryParameters['page'] ?? '1',
              );
              return customerJson(
                customerPage(
                  [customerReviewJson(id: 90 + page)],
                  next: page == 2 ? '?page=3' : '?page=2',
                  total: 3,
                ),
              );
            }
            return null;
          },
        );
        final controller = harness.controller;
        if (public) await controller.loadProductReviews(customerProduct());
        Future<void> loadMore() => public
            ? controller.loadMoreProductReviews(customerProduct())
            : controller.loadMoreReviews();
        await loadMore();
        await loadMore();
        final count = harness.requests.length;
        await loadMore();
        expect(harness.requests, hasLength(count));
        if (public) {
          final state = controller.reviewState('7');
          expect(state.error, isA<CustomerApiFailure>());
          expect(state.hasMore, isFalse);
          expect(state.reviews.map((review) => review.id), ['91', '92', '93']);
          await controller.loadProductReviews(customerProduct(), refresh: true);
          expect(state.error, isNull);
          expect(state.hasMore, isTrue);
        } else {
          expect(controller.reviewsError, isA<CustomerApiFailure>());
          expect(controller.reviewsHasMore, isFalse);
          expect(controller.reviews.map((review) => review.id), [
            '91',
            '92',
            '93',
          ]);
          await controller.refreshReviews();
          expect(controller.reviewsError, isNull);
          expect(controller.reviewsHasMore, isTrue);
        }
        await loadMore();
        expect(harness.requests.length, greaterThan(count));
      },
    );
  }

  for (final public in [false, true]) {
    test(
      '${public ? 'public' : 'my'} review page 2 retries after transient 503 without losing page 1',
      () async {
        final path = public
            ? '/tienda/productos/producto-prueba/resenas'
            : '/cliente/resenas';
        var firstPageAttempts = 0;
        var secondPageAttempts = 0;
        final harness = await open(
          respond: (request) {
            if (!request.url.path.endsWith(path)) return null;
            if (request.url.queryParameters['page'] == '2') {
              secondPageAttempts++;
              if (secondPageAttempts == 1) {
                return customerJson({
                  'message': 'Servicio temporalmente no disponible',
                }, status: 503);
              }
              return customerJson(
                customerPage([
                  customerReviewJson(),
                  customerReviewJson(id: 92),
                ], total: 2),
              );
            }
            firstPageAttempts++;
            return customerJson(
              customerPage([customerReviewJson()], next: '?page=2', total: 2),
            );
          },
        );
        final controller = harness.controller;
        if (public) await controller.loadProductReviews(customerProduct());
        final state = controller.reviewState('7');
        List<CustomerReview> items() =>
            public ? state.reviews : controller.reviews;
        CustomerApiFailure? error() =>
            public ? state.error : controller.reviewsError;
        bool hasMore() => public ? state.hasMore : controller.reviewsHasMore;
        bool loadingMore() =>
            public ? state.loadingMore : controller.loadingMoreReviews;
        Future<void> loadMore() => public
            ? controller.loadMoreProductReviews(customerProduct())
            : controller.loadMoreReviews();

        expect(items().map((review) => review.id), ['91']);
        expect(hasMore(), isTrue);
        await loadMore();
        expect(secondPageAttempts, 1);
        expect(error()!.statusCode, 503);
        expect(items().map((review) => review.id), ['91']);
        expect(hasMore(), isTrue);
        expect(loadingMore(), isFalse);
        expect(harness.auth.isSignedIn, isTrue);

        await loadMore();
        expect(secondPageAttempts, 2);
        expect(firstPageAttempts, 1);
        expect(error(), isNull);
        expect(items().map((review) => review.id), ['91', '92']);
        expect(hasMore(), isFalse);
        expect(loadingMore(), isFalse);
        final pageRequests = harness.requests
            .where(
              (request) =>
                  request.url.path.endsWith(path) &&
                  request.url.queryParameters['page'] == '2',
            )
            .toList();
        expect(pageRequests, hasLength(2));
        expect(pageRequests.first.url, pageRequests.last.url);
        for (final request in pageRequests) {
          expect(
            request.headers['Authorization'],
            public ? null : 'Bearer $customerToken',
          );
        }
        final count = harness.requests.length;
        await loadMore();
        expect(harness.requests, hasLength(count));
      },
    );
  }

  test('save refreshes my reviews while an older read is pending and discards its stale result', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    var holdNextOwnRead = false;
    var saved = false;
    final updated = customerReviewJson(
      rating: 4,
      comment: 'Comentario actualizado por el servidor',
    );
    final stalePage = customerJson(
      customerPage(
        [customerReviewJson(comment: 'Comentario anterior')],
        next: '?page=99',
        total: 99,
      ),
    );
    addTearDown(() {
      if (!pending.isCompleted) pending.complete(stalePage);
    });
    final harness = await open(
      respond: (request) {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/cliente/resenas')) {
          if (holdNextOwnRead) {
            holdNextOwnRead = false;
            started.complete();
            return pending.future;
          }
          return customerJson(
            customerPage([
              saved ? updated : customerReviewJson(),
              if (saved) customerReviewJson(id: 92, productId: 8),
            ]),
          );
        }
        if (request.url.path.endsWith('/tienda/productos/producto-prueba')) {
          return customerJson(
            customerDetailsJson(
              state: 'publicada',
              mine: saved ? updated : customerReviewJson(),
            ),
          );
        }
        if (request.method == 'PUT' && request.url.path.endsWith('/resenas')) {
          saved = true;
          return customerJson({'data': updated});
        }
        return null;
      },
    );
    final controller = harness.controller;
    holdNextOwnRead = true;
    final oldRead = controller.refreshReviews();
    await started.future;
    expect(controller.loadingReviews, isTrue);
    await controller
        .saveReview(
          customerProduct(),
          4,
          'Comentario actualizado por el servidor',
        )
        .timeout(const Duration(seconds: 3));
    expect(pending.isCompleted, isFalse);
    expect(controller.reviews.map((review) => review.id), ['91', '92']);
    expect(controller.reviews.first.rating, 4);
    expect(
      controller.reviews.first.comment,
      'Comentario actualizado por el servidor',
    );
    expect(controller.loadingReviews, isFalse);

    pending.complete(stalePage);
    await oldRead;
    expect(controller.reviews.map((review) => review.id), ['91', '92']);
    expect(controller.reviews.first.rating, 4);
    expect(
      controller.reviews.first.comment,
      'Comentario actualizado por el servidor',
    );
    expect(controller.reviewFor('7')!.rating, 4);
    expect(controller.reviewsHasMore, isFalse);
    expect(controller.reviewsError, isNull);
    expect(controller.loadingReviews, isFalse);
    expect(controller.loadingMoreReviews, isFalse);
    expect(controller.reviewBusy, isFalse);
  });

  test(
    'favorite 409 selects the item and a failed refresh does not undo it',
    () async {
      var conflict = false;
      final harness = await open(
        respond: (request) {
          if (request.method == 'POST' &&
              request.url.path.endsWith('/favoritos')) {
            conflict = true;
            return customerJson({'message': 'Ya existe'}, status: 409);
          }
          if (conflict && request.url.path.endsWith('/favoritos')) {
            return customerJson({}, status: 503);
          }
          return null;
        },
      );
      await harness.controller.toggleFavorite(customerProduct(id: '8'));
      expect(harness.controller.isFavorite('8'), isTrue);
      expect(harness.controller.favoriteCount, 2);
      expect(harness.controller.favoriteBusy('8'), isFalse);
      expect(harness.controller.favoritesError!.statusCode, 503);
    },
  );

  test(
    'a 401 clears the session, private collections and product review caches',
    () async {
      var unauthorized = false;
      final harness = await open(
        respond: (request) {
          if (unauthorized && request.url.path.endsWith('/direcciones')) {
            return customerJson({'message': 'Sesión expirada'}, status: 401);
          }
          return null;
        },
      );
      await harness.controller.loadProductReviews(customerProduct());
      unauthorized = true;
      await harness.controller.refreshAddresses();
      expect(harness.auth.isSignedIn, isFalse);
      expect(harness.controller.addresses, isEmpty);
      expect(harness.controller.favoriteProducts, isEmpty);
      expect(harness.controller.reviews, isEmpty);
      expect(harness.controller.reviewState('7').summary, isNull);
      expect(harness.controller.detailedProduct('7'), isNull);
      expect(harness.controller.loadingAddresses, isFalse);
      expect(await harness.storage.read(), isNull);
      final count = harness.requests.length;
      await harness.controller.refreshAll();
      expect(harness.requests, hasLength(count));
    },
  );

  for (final legal in [false, true]) {
    test('403 preserves session and exposes documentsPending=$legal', () async {
      final harness = await open(
        respond: (request) {
          if (request.method == 'POST' &&
              request.url.path.endsWith('/favoritos')) {
            return customerJson({
              'message': legal ? 'Acepta los documentos' : 'No autorizado',
              if (legal) 'documentos_pendientes': ['terminos'],
            }, status: 403);
          }
          return null;
        },
      );
      await expectLater(
        harness.controller.toggleFavorite(customerProduct(id: '8')),
        throwsA(
          status(403)
              .having((e) => e.documentsPending, 'documentsPending', legal),
        ),
      );
      expect(harness.auth.isSignedIn, isTrue);
      expect(harness.controller.addresses, isNotEmpty);
      expect(harness.controller.isFavorite('8'), isFalse);
      expect(harness.controller.favoriteBusy('8'), isFalse);
    });
  }

  test('legal acceptance posts once and reloads account data', () async {
    final harness = await open(
      respond: (request) {
        if (request.url.path.endsWith('/documentos')) {
          return customerJson({
            'data': {
              'pendientes': [
                {'cuerpo': 'Términos de prueba'},
              ],
            },
          });
        }
        if (request.url.path.endsWith('/documentos/aceptar')) {
          return http.Response('', 204);
        }
        return null;
      },
    );
    expect(
      (await harness.controller.legalDocuments()).single.body,
      'Términos de prueba',
    );
    harness.requests.clear();
    await harness.controller.acceptLegalDocuments();
    final acceptance = harness.requests
        .where((request) => request.method == 'POST')
        .single;
    expect(jsonDecode(acceptance.body), {'acepta_terminos': true});
    expect(
      harness.requests.where((request) => request.method == 'GET'),
      hasLength(3),
    );
    expect(harness.auth.isSignedIn, isTrue);
  });

  test(
    '429 blocks subsequent calls during Retry-After and logout clears cooldown',
    () async {
      var limited = false;
      final harness = await open(
        respond: (request) {
          if (limited && request.url.path.endsWith('/direcciones')) {
            return customerJson(
              {},
              status: 429,
              headers: {'retry-after': '30'},
            );
          }
          return null;
        },
      );
      limited = true;
      await harness.controller.refreshAddresses();
      expect(
        harness.controller.addressesError!.retryAfter,
        const Duration(seconds: 30),
      );
      final count = harness.requests.length;
      await expectLater(
        harness.controller.toggleFavorite(customerProduct(id: '8')),
        throwsA(
          status(429).having(
            (e) => e.retryAfter!.inMilliseconds,
            'remaining milliseconds',
            inInclusiveRange(1, 30000),
          ),
        ),
      );
      await expectLater(
        harness.controller.legalDocuments(),
        throwsA(status(429)),
      );
      await harness.controller.refreshAll();
      expect(harness.requests, hasLength(count));
      expect(harness.auth.isSignedIn, isTrue);
      expect(await harness.auth.signOut(), isTrue);
      limited = false;
      await harness.signIn(userId: 102);
      expect(harness.controller.user!.id, '102');
      expect(harness.controller.addressesError, isNull);
      expect(harness.controller.addresses, isNotEmpty);
      expect(harness.requests.length, greaterThan(count));
    },
  );

  test(
    'old account private read responses cannot populate the new account',
    () async {
      final pending = <String, Completer<http.Response>>{};
      final started = Completer<void>();
      final harness = await open(
        signedIn: false,
        respond: (request) {
          if (request.headers['Authorization'] == 'Bearer fixture-token-101') {
            final response = pending[request.url.path] ??=
                Completer<http.Response>();
            if (pending.length == 3 && !started.isCompleted) started.complete();
            return response.future;
          }
          if (request.url.path.endsWith('/direcciones')) {
            return customerJson({
              'data': [customerAddressJson(id: 22)],
            });
          }
          if (request.url.path.endsWith('/favoritos')) {
            return customerJson(customerPage([customerProductJson(id: 8)]));
          }
          if (request.url.path.endsWith('/resenas')) {
            return customerJson(
              customerPage([customerReviewJson(id: 92, productId: 8)]),
            );
          }
          return null;
        },
      );
      await harness.signIn(waitForData: false);
      final oldReads = harness.controller.refreshAll();
      await started.future;
      expect(pending, hasLength(3));
      expect(await harness.auth.signOut(), isTrue);
      await harness.signIn(userId: 102);
      pending['/api/v1/cliente/direcciones']!.complete(
        customerJson({
          'data': [customerAddressJson()],
        }),
      );
      pending['/api/v1/cliente/favoritos']!.complete(
        customerJson(customerPage([customerProductJson()])),
      );
      pending['/api/v1/cliente/resenas']!.complete(
        customerJson(customerPage([customerReviewJson()])),
      );
      await oldReads;
      expect(harness.controller.user!.id, '102');
      expect(harness.controller.addresses.single.id, '22');
      expect(harness.controller.favoriteProducts.single.id, '8');
      expect(harness.controller.reviews.single.id, '92');
      expect(harness.controller.isFavorite('7'), isFalse);
      expect(harness.controller.loadingAddresses, isFalse);
      expect(harness.controller.loadingFavorites, isFalse);
      expect(harness.controller.loadingReviews, isFalse);
    },
  );

  for (final code in [401, 429]) {
    test(
      'late $code from old account cannot invalidate or throttle new account',
      () async {
        final pending = Completer<http.Response>();
        final started = Completer<void>();
        var delay = false;
        final harness = await open(
          respond: (request) {
            if (delay &&
                request.url.path.endsWith('/direcciones') &&
                request.headers['Authorization'] ==
                    'Bearer fixture-token-101') {
              started.complete();
              return pending.future;
            }
            return null;
          },
        );
        delay = true;
        final old = harness.controller.refreshAddresses();
        await started.future;
        expect(await harness.auth.signOut(), isTrue);
        await harness.signIn(userId: 102);
        pending.complete(
          customerJson({}, status: code, headers: {'retry-after': '60'}),
        );
        await old;
        expect(harness.auth.isSignedIn, isTrue);
        expect(harness.controller.user!.id, '102');
        expect(harness.controller.requireSession(), 'fixture-token-102');
        expect(harness.controller.addressesError, isNull);
      },
    );
  }

  test(
    'late successful address mutation after user switch is discarded',
    () async {
      final pending = Completer<http.Response>();
      final started = Completer<void>();
      final harness = await open(
        respond: (request) {
          if (request.method == 'POST' &&
              request.url.path.endsWith('/direcciones')) {
            started.complete();
            return pending.future;
          }
          return null;
        },
      );
      final save = harness.controller.saveAddress(customerAddressInput);
      final rejected = expectLater(save, throwsA(isA<CustomerApiFailure>()));
      await started.future;
      expect(await harness.auth.signOut(), isTrue);
      await harness.signIn(userId: 102);
      final count = harness.requests.length;
      pending.complete(
        customerJson({'data': customerAddressJson(id: 99)}, status: 201),
      );
      await rejected;
      expect(
        harness.controller.addresses.map((address) => address.id),
        isNot(contains('99')),
      );
      expect(harness.controller.addressBusy, isFalse);
      expect(harness.requests, hasLength(count));
    },
  );

  test('late public product results after user switch do not restore old review state', () async {
    final details = Completer<http.Response>();
    final reviews = Completer<http.Response>();
    final started = Completer<void>();
    var reads = 0;
    final harness = await open(
      respond: (request) {
        if (request.url.path.endsWith('/tienda/productos/producto-prueba')) {
          if (++reads == 2) started.complete();
          return details.future;
        }
        if (request.url.path.endsWith(
          '/tienda/productos/producto-prueba/resenas',
        )) {
          if (++reads == 2) started.complete();
          return reviews.future;
        }
        return null;
      },
    );
    final old = harness.controller.loadProductReviews(customerProduct());
    await started.future;
    expect(await harness.auth.signOut(), isTrue);
    await harness.signIn(userId: 102);
    details.complete(
      customerJson(
        customerDetailsJson(state: 'publicada', mine: customerReviewJson()),
      ),
    );
    reviews.complete(customerJson(customerPage([customerReviewJson()])));
    await old;
    expect(harness.controller.reviewState('7').summary, isNull);
    expect(harness.controller.reviewState('7').reviews, isEmpty);
    expect(harness.controller.detailedProduct('7'), isNull);
  });

  test(
    'forced address refresh discards an older response within the same session',
    () async {
      final pending = Completer<http.Response>();
      var reads = 0;
      final harness = await open(
        respond: (request) {
          if (request.url.path.endsWith('/direcciones')) {
            reads++;
            if (reads == 2) return pending.future;
            if (reads == 3) {
              return customerJson({
                'data': [customerAddressJson(id: 33)],
              });
            }
          }
          return null;
        },
      );
      final old = harness.controller.refreshAddresses();
      await harness.controller.refreshAddresses(force: true);
      pending.complete(
        customerJson({
          'data': [customerAddressJson(id: 22)],
        }),
      );
      await old;
      expect(harness.controller.addresses.single.id, '33');
      expect(harness.controller.selectedAddress!.id, '33');
    },
  );

  test(
    'disposing controller discards late 401 without invalidating shared auth',
    () async {
      final pending = Completer<http.Response>();
      final started = Completer<void>();
      var delay = false;
      final harness = await open(
        respond: (request) {
          if (delay && request.url.path.endsWith('/direcciones')) {
            started.complete();
            return pending.future;
          }
          return null;
        },
      );
      delay = true;
      final old = harness.controller.refreshAddresses();
      await started.future;
      var notifications = 0;
      harness.controller.addListener(() => notifications++);
      harness.disposeController();
      pending.complete(customerJson({}, status: 401));
      await old;
      expect(harness.auth.isSignedIn, isTrue);
      expect((await harness.storage.read())!.token, customerToken);
      expect(notifications, 0);
    },
  );

  group('review validation and backend eligibility', () {
    for (final invalid in [
      (rating: 0, comment: 'Comentario válido', field: 'valoracion'),
      (rating: 6, comment: 'Comentario válido', field: 'valoracion'),
      (rating: 5, comment: 'a' * 9, field: 'comentario'),
      (rating: 5, comment: 'a' * 1001, field: 'comentario'),
      (rating: 5, comment: '    corto    ', field: 'comentario'),
    ]) {
      test(
        'rejects ${invalid.field}, rating ${invalid.rating}, length ${invalid.comment.length} before HTTP',
        () async {
          final harness = await open();
          harness.requests.clear();
          await expectLater(
            harness.controller.saveReview(
              customerProduct(),
              invalid.rating,
              invalid.comment,
            ),
            throwsA(
              status(422)
                  .having((e) => e.fields, 'fields', contains(invalid.field)),
            ),
          );
          expect(harness.requests, isEmpty);
          expect(harness.controller.reviewBusy, isFalse);
        },
      );
    }

    for (final length in [10, 1000]) {
      test(
        'allows trimmed comment boundary $length and creates with POST',
        () async {
          var saved = false;
          final harness = await open(
            respond: (request) {
              if (request.url.path.endsWith(
                '/tienda/productos/producto-prueba',
              )) {
                return customerJson(
                  customerDetailsJson(
                    state: saved ? 'publicada' : 'puede',
                    mine: saved ? customerReviewJson() : null,
                  ),
                );
              }
              if (request.method == 'POST' &&
                  request.url.path.endsWith('/resenas')) {
                saved = true;
                expect(jsonDecode(request.body), {
                  'valoracion': 5,
                  'comentario': 'a' * length,
                });
                return customerJson({
                  'data': customerReviewJson(comment: 'a' * length),
                }, status: 201);
              }
              return null;
            },
          );
          await harness.controller.saveReview(
            customerProduct(),
            5,
            '  ${'a' * length}  ',
          );
          expect(saved, isTrue);
          expect(harness.controller.reviewFor('7')!.id, '91');
          expect(harness.controller.reviewBusy, isFalse);
          expect(
            harness.requests.where((request) => request.method == 'POST'),
            hasLength(1),
          );
        },
      );
    }

    for (final state in ['invitado', 'sin_compra', 'pendiente', 'retirada']) {
      test(
        'backend state $state prevents publishing despite a local review',
        () async {
          final harness = await open(
            respond: (request) {
              if (request.url.path.endsWith(
                '/tienda/productos/producto-prueba',
              )) {
                return customerJson(customerDetailsJson(state: state));
              }
              return null;
            },
          );
          expect(harness.controller.reviewFor('7'), isNotNull);
          harness.requests.clear();
          await expectLater(
            harness.controller.saveReview(
              customerProduct(),
              5,
              'Comentario de prueba',
            ),
            throwsA(status(403)),
          );
          expect(harness.requests, hasLength(1));
          expect(harness.requests.single.method, 'GET');
          expect(harness.auth.isSignedIn, isTrue);
          expect(harness.controller.reviewBusy, isFalse);
        },
      );
    }

    test('published backend state edits with PUT and uses refreshed product details', () async {
      var saved = false;
      final updated = customerReviewJson(
        rating: 4,
        comment: 'Comentario actualizado',
      );
      final harness = await open(
        respond: (request) {
          if (request.method == 'GET' &&
              request.url.path.endsWith('/cliente/resenas')) {
            return customerJson(
              customerPage([saved ? updated : customerReviewJson()]),
            );
          }
          if (request.url.path.endsWith('/tienda/productos/producto-prueba')) {
            return customerJson(
              customerDetailsJson(
                state: 'publicada',
                mine: saved ? updated : customerReviewJson(),
              ),
            );
          }
          if (request.method == 'PUT' &&
              request.url.path.endsWith('/resenas')) {
            expect(jsonDecode(request.body), {
              'valoracion': 4,
              'comentario': 'Comentario actualizado',
            });
            saved = true;
            return customerJson({'data': updated});
          }
          return null;
        },
      );
      await harness.controller.saveReview(
        customerProduct(),
        4,
        'Comentario actualizado',
      );
      expect(
        harness.requests.where((request) => request.method == 'PUT'),
        hasLength(1),
      );
      expect(
        harness.requests.where((request) => request.method == 'POST'),
        isEmpty,
      );
      expect(harness.controller.reviews.single.rating, 4);
    });
  });

  test('my and public reviews paginate, deduplicate IDs and keep public requests anonymous', () async {
    final harness = await open(
      respond: (request) {
        if (request.method == 'GET' && request.url.path.endsWith('/resenas')) {
          final second = request.url.queryParameters['page'] == '2';
          return customerJson(
            customerPage(
              [customerReviewJson(), if (second) customerReviewJson(id: 92)],
              next: second ? null : '?page=2',
              total: 2,
            ),
          );
        }
        return null;
      },
    );
    expect(harness.controller.reviewsHasMore, isTrue);
    await harness.controller.loadMoreReviews();
    expect(harness.controller.reviews.map((review) => review.id), ['91', '92']);
    expect(harness.controller.reviewsHasMore, isFalse);
    await harness.controller.loadProductReviews(customerProduct());
    expect(harness.controller.reviewState('7').hasMore, isTrue);
    await harness.controller.loadMoreProductReviews(customerProduct());
    final state = harness.controller.reviewState('7');
    expect(state.reviews.map((review) => review.id), ['91', '92']);
    expect(state.hasMore, isFalse);
    final count = harness.requests.length;
    await harness.controller.loadMoreReviews();
    await harness.controller.loadMoreProductReviews(customerProduct());
    expect(harness.requests, hasLength(count));
    for (final request in harness.requests.where(
      (r) => r.url.path.endsWith('/resenas'),
    )) {
      expect(
        request.headers['Authorization'],
        request.url.path.contains('/cliente/') ? 'Bearer $customerToken' : null,
      );
    }
  });

  test(
    'delete review uses review ID and reloads eligibility without local review',
    () async {
      var deleted = false;
      final harness = await open(
        respond: (request) {
          if (deleted &&
              request.method == 'GET' &&
              request.url.path.endsWith('/cliente/resenas')) {
            return customerJson(customerPage([]));
          }
          if (request.method == 'DELETE' &&
              request.url.path.endsWith('/resenas/91')) {
            deleted = true;
            return http.Response('', 204);
          }
          if (request.url.path.endsWith('/tienda/productos/producto-prueba')) {
            return customerJson(
              customerDetailsJson(
                state: deleted ? 'puede' : 'publicada',
                mine: deleted ? null : customerReviewJson(),
              ),
            );
          }
          if (deleted &&
              request.url.path.endsWith(
                '/tienda/productos/producto-prueba/resenas',
              )) {
            return customerJson(customerPage([]));
          }
          return null;
        },
      );
      await harness.controller.loadProductReviews(customerProduct());
      await harness.controller.deleteReview('7');
      expect(deleted, isTrue);
      expect(harness.controller.reviews, isEmpty);
      expect(harness.controller.reviewFor('7'), isNull);
      expect(harness.controller.reviewState('7').summary!.canReview, isTrue);
      expect(harness.controller.reviewState('7').reviews, isEmpty);
      expect(
        harness.requests.where((request) => request.method == 'DELETE'),
        hasLength(1),
      );
    },
  );

  test(
    'inactive product cannot be opened for editing and triggers no request',
    () async {
      final harness = await open();
      harness.requests.clear();
      await expectLater(
        harness.controller.productForReview(reviewReference(active: false)),
        throwsA(isA<CustomerApiFailure>()),
      );
      expect(harness.requests, isEmpty);
    },
  );
}
