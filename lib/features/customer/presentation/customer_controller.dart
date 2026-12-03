import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../auth/domain/entities/auth_session.dart';
import '../../auth/presentation/providers/auth_controller.dart';
import '../../addresses/domain/entities/customer_address.dart';
import '../../products/domain/entities/product.dart';
import '../../reviews/domain/entities/customer_review.dart';
import '../domain/customer_models.dart';

class CustomerController extends ChangeNotifier {
  CustomerController({required this.auth, required this.repository}) {
    auth.addListener(_sessionChanged);
    _sessionChanged();
  }
  final AuthController auth;
  final CustomerApiRepository repository;
  String? _token;
  int _generation = 0;
  bool _disposed = false;
  int get sessionVersion => _generation;
  bool get authenticated =>
      _token != null && auth.isSignedIn && auth.session?.token == _token;
  AuthUser? get user => authenticated ? auth.user : null;
  List<CustomerAddress> addresses = const [];
  List<Product> favoriteProducts = const [];
  List<CustomerReview> reviews = const [];
  List<DeliveryArea> deliveryAreas = const [];
  bool loadingAddresses = false, addressBusy = false, loadingFavorites = false;
  bool loadingReviews = false,
      loadingMoreReviews = false,
      reviewBusy = false,
      loadingDeliveryAreas = false;
  CustomerApiFailure? addressesError,
      favoritesError,
      reviewsError,
      deliveryAreasError;
  int favoriteCount = 0;
  DateTime? _cooldownUntil;
  final Set<String> _favorites = {}, _favoritePending = {};
  final Map<String, ProductReviewState> _reviewStates = {};
  final Map<String, Product> _detailProducts = {};
  final Map<String, ProductDetails> _details = {};
  String? _selectedAddressId;
  Uri? _nextReviews;
  final Set<Uri> _visitedReviewPages = {};
  bool get reviewsHasMore => _nextReviews != null;
  int _addressRead = 0, _favoriteRead = 0, _reviewsRead = 0;
  Future<void>? _addressTask, _favoritesTask, _reviewsTask, _areasTask;

  bool _current(int generation) => !_disposed && generation == _generation;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    final next = auth.isSignedIn ? auth.session!.token : null;
    if (next == _token) return;
    _token = next;
    _generation++;
    addresses = const [];
    favoriteProducts = const [];
    reviews = const [];
    _favorites.clear();
    _favoritePending.clear();
    _reviewStates.clear();
    _detailProducts.clear();
    _details.clear();
    favoriteCount = 0;
    _selectedAddressId = null;
    _nextReviews = null;
    _visitedReviewPages.clear();
    loadingAddresses = addressBusy = loadingFavorites = loadingReviews =
        loadingMoreReviews = reviewBusy = false;
    addressesError = favoritesError = reviewsError = null;
    _cooldownUntil = null;
    _addressTask = _favoritesTask = _reviewsTask = null;
    _notify();
    if (next != null) {
      final generation = _generation;
      scheduleMicrotask(() {
        if (_current(generation)) unawaited(refreshAll());
      });
    }
  }

  String requireSession() {
    if (!authenticated) {
      throw const CustomerApiFailure(
        'Inicia sesión para acceder a tu cuenta.',
        statusCode: 401,
      );
    }
    _checkCooldown();
    return _token!;
  }

  void _checkCooldown() {
    final until = _cooldownUntil;
    if (until != null && DateTime.now().isBefore(until)) {
      final remaining = until.difference(DateTime.now());
      throw CustomerApiFailure(
        'Espera ${remaining.inSeconds + 1} segundos antes de reintentar.',
        statusCode: 429,
        retryAfter: remaining,
      );
    }
  }

  Future<T> _call<T>(String? token, Future<T> Function() action) async {
    final generation = _generation;
    try {
      _checkCooldown();
      return await action();
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && (token == null || token == _token)) {
        if (error.statusCode == 401 && token != null) {
          await auth.invalidateSession(token);
        }
        if (error.statusCode == 429) {
          _cooldownUntil = DateTime.now().add(
            error.retryAfter ?? const Duration(seconds: 60),
          );
        }
      }
      rethrow;
    } catch (_) {
      throw const CustomerApiFailure(
        'No se pudieron cargar los datos de la tienda. Inténtalo de nuevo.',
      );
    }
  }

  void _ensureCurrent(int generation) {
    if (!_current(generation)) {
      throw const CustomerApiFailure(
        'La sesión cambió. Vuelve a abrir esta pantalla.',
      );
    }
  }

  Future<void> refreshAll() async {
    await Future.wait([
      refreshAddresses(),
      refreshFavorites(),
      refreshReviews(),
    ]);
  }

  CustomerAddress? get selectedAddress {
    if (!authenticated) return null;
    return addresses
        .where(
          (a) =>
              a.id == _selectedAddressId &&
              a.hasCoverage &&
              a.shippingCents != null,
        )
        .firstOrNull;
  }

  void _reconcileAddress() {
    if (selectedAddress != null) return;
    final available = addresses.where(
      (a) => a.hasCoverage && a.shippingCents != null,
    );
    _selectedAddressId =
        available.where((a) => a.isPrimary).firstOrNull?.id ??
        available.firstOrNull?.id;
  }

  Future<void> selectAddress(String id) async {
    requireSession();
    if (!addresses.any(
      (a) => a.id == id && a.hasCoverage && a.shippingCents != null,
    )) {
      throw const CustomerApiFailure(
        'Esta dirección no tiene una tarifa de envío disponible.',
      );
    }
    _selectedAddressId = id;
    _notify();
  }

  Future<void> refreshAddresses({bool force = false}) {
    if (!authenticated) return Future.value();
    if (loadingAddresses && !force) return _addressTask ?? Future.value();
    final generation = _generation, read = ++_addressRead;
    final token = _token!;
    loadingAddresses = true;
    addressesError = null;
    _notify();
    return _addressTask = (() async {
      try {
        final list = await _call(token, () => repository.addresses(token));
        if (_current(generation) && read == _addressRead) {
          addresses = List.unmodifiable(list);
          _reconcileAddress();
        }
      } on CustomerApiFailure catch (error) {
        if (_current(generation) && read == _addressRead) {
          addressesError = error;
        }
      } finally {
        if (_current(generation) && read == _addressRead) {
          loadingAddresses = false;
          _notify();
        }
      }
    })();
  }

  Future<void> loadDeliveryAreas() {
    if (deliveryAreas.isNotEmpty) return Future.value();
    if (loadingDeliveryAreas) return _areasTask ?? Future.value();
    loadingDeliveryAreas = true;
    deliveryAreasError = null;
    _notify();
    return _areasTask = (() async {
      try {
        deliveryAreas = List.unmodifiable(
          await _call(null, repository.deliveryAreas),
        );
      } on CustomerApiFailure catch (error) {
        deliveryAreasError = error;
      } finally {
        loadingDeliveryAreas = false;
        _notify();
      }
    })();
  }

  Future<T> _addressMutation<T>(
    Future<T> Function(String token, int generation) work,
  ) async {
    final token = requireSession(), generation = _generation;
    if (addressBusy) {
      throw const CustomerApiFailure('Ya se está guardando una dirección.');
    }
    addressBusy = true;
    _notify();
    try {
      return await work(token, generation);
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && error.statusCode == 404) {
        await refreshAddresses(force: true);
      }
      rethrow;
    } finally {
      if (_current(generation)) {
        addressBusy = false;
        _notify();
      }
    }
  }

  Future<CustomerAddress> saveAddress(AddressInput input, {String? id}) =>
      _addressMutation((token, generation) async {
        final saved = await _call(
          token,
          () => repository.saveAddress(token, input, id: id),
        );
        _ensureCurrent(generation);
        _addressRead++;
        addresses = List.unmodifiable([
          saved,
          ...addresses.where((a) => a.id != saved.id),
        ]);
        _reconcileAddress();
        _notify();
        // A confirmed save remains successful even if the subsequent GET fails.
        await refreshAddresses(force: true);
        return saved;
      });
  Future<void> makePrimaryAddress(String id) =>
      _addressMutation((token, generation) async {
        await _call(token, () => repository.makePrimary(token, id));
        _ensureCurrent(generation);
        _selectedAddressId = id;
        await refreshAddresses(force: true);
      });
  Future<void> deleteAddress(String id) =>
      _addressMutation((token, generation) async {
        await _call(token, () => repository.deleteAddress(token, id));
        _ensureCurrent(generation);
        _addressRead++;
        addresses = List.unmodifiable(addresses.where((a) => a.id != id));
        _reconcileAddress();
        _notify();
        await refreshAddresses(force: true);
      });

  bool isFavorite(String id) => authenticated && _favorites.contains(id);
  bool favoriteBusy(String id) =>
      _favoritePending.contains(id) || loadingFavorites;
  Future<void> refreshFavorites({bool force = false}) {
    if (!authenticated) return Future.value();
    if (loadingFavorites && !force) return _favoritesTask ?? Future.value();
    final generation = _generation, read = ++_favoriteRead;
    final token = _token!;
    loadingFavorites = true;
    favoritesError = null;
    _notify();
    return _favoritesTask = (() async {
      try {
        final list = <Product>[];
        final visited = <Uri>{};
        final ids = <String>{};
        Uri? next;
        int total = 0;
        do {
          if (next != null && (!visited.add(next) || visited.length > 1000)) {
            throw const CustomerApiFailure(
              'La paginación de favoritos no es válida.',
            );
          }
          final page = await _call(
            token,
            () => repository.favorites(token, next: next),
          );
          if (!_current(generation) || read != _favoriteRead) return;
          for (final product in page.items) {
            if (ids.add(product.id)) list.add(product);
          }
          next = page.next;
          total = page.total;
        } while (next != null);
        if (_current(generation) && read == _favoriteRead) {
          favoriteProducts = List.unmodifiable(list);
          _favorites
            ..clear()
            ..addAll(ids);
          favoriteCount = total;
        }
      } on CustomerApiFailure catch (error) {
        if (_current(generation) && read == _favoriteRead) {
          favoritesError = error;
        }
      } finally {
        if (_current(generation) && read == _favoriteRead) {
          loadingFavorites = false;
          _notify();
        }
      }
    })();
  }

  Future<void> toggleFavorite(Product product) async {
    final token = requireSession(), generation = _generation;
    if (favoriteBusy(product.id)) return;
    _favoritePending.add(product.id);
    _favoriteRead++;
    _notify();
    try {
      final result = await _call(
        token,
        () =>
            repository.setFavorite(token, product.id, !isFavorite(product.id)),
      );
      _ensureCurrent(generation);
      if (result.selected) {
        _favorites.add(product.id);
      } else {
        _favorites.remove(product.id);
      }
      favoriteProducts = List.unmodifiable([
        if (result.selected) product,
        ...favoriteProducts.where((p) => p.id != product.id),
      ]);
      favoriteCount = result.count < 0 ? _favorites.length : result.count;
      _notify();
      await refreshFavorites(force: true);
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && error.statusCode == 404) {
        await refreshFavorites(force: true);
      }
      rethrow;
    } finally {
      if (_current(generation)) {
        _favoritePending.remove(product.id);
        _notify();
      }
    }
  }

  CustomerReview? reviewFor(String productId) {
    final summary = _reviewStates[productId]?.summary;
    if (summary != null) {
      return summary.state == 'publicada' ? summary.mine : null;
    }
    return reviews.where((r) => r.productId == productId).firstOrNull;
  }

  ProductReviewState reviewState(String productId) =>
      _reviewStates.putIfAbsent(productId, ProductReviewState.new);
  Product? detailedProduct(String productId) => _detailProducts[productId];
  ProductDetails? productDetails(String productId) => _details[productId];
  Future<void> loadProductReviews(
    Product product, {
    bool refresh = false,
  }) async {
    final state = reviewState(product.id);
    if (!refresh && (state.loading || state.summary != null)) return;
    final generation = _generation;
    final read = ++state.readVersion;
    final token = authenticated ? _token : null;
    state.loading = true;
    state.loadingMore = false;
    state.error = null;
    _notify();
    try {
      final detailsTask =
          _call(
            token,
            () => repository.productDetails(product, token: token),
          ).then((details) {
            if (_current(generation) && read == state.readVersion) {
              _detailProducts[product.id] = details.product;
              _details[product.id] = details;
              state.summary = details.summary;
              _notify();
            }
            return details;
          });
      final results = await Future.wait<Object>([
        detailsTask,
        product.slug?.isNotEmpty == true
            ? _call(null, () => repository.productReviews(product))
            : detailsTask.then(
                (details) => _call(
                  null,
                  () => repository.productReviews(details.product),
                ),
              ),
      ]);
      if (!_current(generation) || read != state.readVersion) return;
      final details = results[0] as ProductDetails,
          page = results[1] as ApiPage<CustomerReview>;
      _detailProducts[product.id] = details.product;
      _details[product.id] = details;
      state.summary = details.summary;
      state.reviews = List.unmodifiable(page.items);
      state.next = page.next;
      state.visitedPages.clear();
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && read == state.readVersion) {
        state.error = error;
      }
    } finally {
      if (_current(generation) && read == state.readVersion) {
        state.loading = false;
        _notify();
      }
    }
  }

  Future<void> loadMoreProductReviews(Product product) async {
    final state = reviewState(product.id);
    if (state.loading || state.loadingMore || !state.hasMore) return;
    final generation = _generation;
    final read = state.readVersion;
    final next = state.next!;
    if (!state.visitedPages.add(next)) {
      state.next = null;
      state.error = const CustomerApiFailure(
        'La paginación de reseñas no es válida. Actualiza la ficha.',
      );
      _notify();
      return;
    }
    state.loadingMore = true;
    state.error = null;
    _notify();
    try {
      final page = await _call(
        null,
        () => repository.productReviews(product, next: next),
      );
      if (!_current(generation) || read != state.readVersion) return;
      final ids = state.reviews.map((r) => r.id).toSet();
      state.reviews = List.unmodifiable([
        ...state.reviews,
        ...page.items.where((r) => ids.add(r.id)),
      ]);
      state.next = page.next;
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && read == state.readVersion) {
        state.visitedPages.remove(next);
        state.error = error;
      }
    } finally {
      if (_current(generation) && read == state.readVersion) {
        state.loadingMore = false;
        _notify();
      }
    }
  }

  Future<void> refreshReviews({bool force = false}) {
    if (!authenticated) return Future.value();
    if (loadingReviews && !force) return _reviewsTask ?? Future.value();
    final token = _token!;
    final generation = _generation, read = ++_reviewsRead;
    loadingReviews = true;
    loadingMoreReviews = false;
    reviewsError = null;
    _notify();
    return _reviewsTask = (() async {
      try {
        final page = await _call(token, () => repository.myReviews(token));
        if (_current(generation) && read == _reviewsRead) {
          reviews = List.unmodifiable(page.items);
          _nextReviews = page.next;
          _visitedReviewPages.clear();
        }
      } on CustomerApiFailure catch (error) {
        if (_current(generation) && read == _reviewsRead) reviewsError = error;
      } finally {
        if (_current(generation) && read == _reviewsRead) {
          loadingReviews = false;
          _notify();
        }
      }
    })();
  }

  Future<void> loadMoreReviews() async {
    if (!authenticated ||
        loadingReviews ||
        loadingMoreReviews ||
        _nextReviews == null) {
      return;
    }
    final token = _token!;
    final generation = _generation, read = _reviewsRead;
    final next = _nextReviews!;
    if (!_visitedReviewPages.add(next)) {
      _nextReviews = null;
      reviewsError = const CustomerApiFailure(
        'La paginación de reseñas no es válida. Actualiza la lista.',
      );
      _notify();
      return;
    }
    loadingMoreReviews = true;
    reviewsError = null;
    _notify();
    try {
      final page = await _call(
        token,
        () => repository.myReviews(token, next: next),
      );
      if (!_current(generation) || read != _reviewsRead) return;
      final ids = reviews.map((r) => r.id).toSet();
      reviews = List.unmodifiable([
        ...reviews,
        ...page.items.where((r) => ids.add(r.id)),
      ]);
      _nextReviews = page.next;
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && read == _reviewsRead) {
        _visitedReviewPages.remove(next);
        reviewsError = error;
      }
    } finally {
      if (_current(generation) && read == _reviewsRead) {
        loadingMoreReviews = false;
        _notify();
      }
    }
  }

  Future<void> saveReview(Product product, int rating, String comment) async {
    final token = requireSession(), generation = _generation;
    if (reviewBusy) {
      throw const CustomerApiFailure('Ya se está guardando una reseña.');
    }
    final fields = <String, String>{
      if (rating < 1 || rating > 5) 'valoracion': 'Elige de 1 a 5 estrellas.',
      if (comment.trim().length < 10 || comment.trim().length > 1000)
        'comentario': 'Escribe de 10 a 1000 caracteres.',
    };
    if (fields.isNotEmpty) {
      throw CustomerApiFailure(
        'Revisa los campos indicados.',
        statusCode: 422,
        fields: fields,
      );
    }
    reviewBusy = true;
    _notify();
    try {
      final details = await _call(
        token,
        () => repository.productDetails(product, token: token),
      );
      _ensureCurrent(generation);
      final summary = details.summary;
      _detailProducts[product.id] = details.product;
      reviewState(product.id).summary = summary;
      _notify();
      if (summary.state != 'puede' && summary.state != 'publicada') {
        throw CustomerApiFailure(
          summary.state == 'retirada'
              ? 'Tu reseña fue retirada por moderación.'
              : 'Solo puedes opinar sobre productos que recibiste.',
          statusCode: 403,
        );
      }
      final saved = await _call(
        token,
        () => repository.saveReview(
          token,
          details.product,
          rating,
          comment,
          editing: summary.state == 'publicada',
        ),
      );
      _ensureCurrent(generation);
      reviews = List.unmodifiable([
        saved,
        ...reviews.where((r) => r.productId != product.id),
      ]);
      reviewState(product.id).summary = ReviewSummary(
        state: 'publicada',
        count: summary.count,
        average: summary.average,
        distribution: summary.distribution,
        mine: saved,
      );
      _notify();
      await Future.wait([
        refreshReviews(force: true),
        loadProductReviews(details.product, refresh: true),
      ]);
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && error.statusCode == 404) {
        await Future.wait([
          refreshReviews(force: true),
          loadProductReviews(product, refresh: true),
        ]);
      }
      rethrow;
    } finally {
      if (_current(generation)) {
        reviewBusy = false;
        _notify();
      }
    }
  }

  Future<void> deleteReview(String productId) async {
    final token = requireSession(), generation = _generation;
    if (reviewBusy) {
      throw const CustomerApiFailure('Ya se está procesando una reseña.');
    }
    final review = reviewFor(productId);
    if (review?.id == null) {
      throw const CustomerApiFailure(
        'La reseña ya no está disponible. Actualiza la lista.',
      );
    }
    reviewBusy = true;
    _notify();
    try {
      await _call(token, () => repository.deleteReview(token, review!.id!));
      _ensureCurrent(generation);
      reviews = List.unmodifiable(reviews.where((r) => r.id != review!.id));
      final state = _reviewStates[productId];
      if (state != null) {
        state.summary = null;
        state.reviews = List.unmodifiable(
          state.reviews.where((r) => r.id != review!.id),
        );
      }
      _notify();
      await Future.wait([
        refreshReviews(force: true),
        if (review!.productSlug != null)
          loadProductReviews(_referenceProduct(review), refresh: true),
      ]);
    } on CustomerApiFailure catch (error) {
      if (_current(generation) && error.statusCode == 404) {
        await Future.wait([
          refreshReviews(force: true),
          if (review!.productSlug != null)
            loadProductReviews(_referenceProduct(review), refresh: true),
        ]);
      }
      rethrow;
    } finally {
      if (_current(generation)) {
        reviewBusy = false;
        _notify();
      }
    }
  }

  Product _referenceProduct(CustomerReview review) => Product(
    id: review.productId,
    slug: review.productSlug,
    name: review.productName,
    subcategoryId: '',
    priceCents: 0,
    rating: 0,
    description: '',
    specifications: const {},
    art: '',
    imageUrls: [if (review.productImage != null) review.productImage!],
  );
  Future<Product> productForReview(CustomerReview review) async {
    if (!review.productActive) {
      throw const CustomerApiFailure('Este producto ya no está a la venta.');
    }
    final token = requireSession(), generation = _generation;
    final details = await _call(
      token,
      () => repository.productDetails(_referenceProduct(review), token: token),
    );
    _ensureCurrent(generation);
    _detailProducts[review.productId] = details.product;
    _details[review.productId] = details;
    reviewState(review.productId).summary = details.summary;
    return details.product;
  }

  Future<List<LegalDocument>> legalDocuments() async {
    final token = requireSession();
    return _call(token, () => repository.legalDocuments(token));
  }

  Future<void> acceptLegalDocuments() async {
    final token = requireSession(), generation = _generation;
    await _call(token, () => repository.acceptLegalDocuments(token));
    _ensureCurrent(generation);
    await refreshAll();
  }

  @override
  void dispose() {
    _disposed = true;
    auth.removeListener(_sessionChanged);
    super.dispose();
  }
}
