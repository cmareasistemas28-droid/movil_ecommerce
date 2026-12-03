import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/catalog_models.dart';
import '../../domain/entities/product.dart';

class StorefrontController extends ChangeNotifier {
  StorefrontController(this.repository, this.auth) {
    auth.addListener(_authChanged);
  }
  final ProductCatalogRepository repository;
  final AuthController auth;
  StoreHome? home;
  List<ProductBrand> brands = const [];
  CatalogFailure? homeError, brandsError;
  bool loading = false, loadingBrands = false, _disposed = false;
  int _version = 0;
  String? _lastToken;
  String? get token => auth.isSignedIn ? auth.session?.token : null;
  DateTime? _retryAt;
  Future<T> call<T>(Future<T> Function(String? token) action) async {
    final session = token;
    if (_retryAt != null && DateTime.now().isBefore(_retryAt!)) {
      throw const CatalogFailure(
        'Espera unos segundos antes de reintentar.',
        status: 429,
      );
    }
    try {
      return await action(session);
    } on CatalogFailure catch (e) {
      if (!_disposed && session == token) {
        if (e.status == 401 && session != null) {
          await auth.invalidateSession(session);
        }
        if (e.status == 429) {
          _retryAt = DateTime.now().add(
            e.retryAfter ?? const Duration(seconds: 60),
          );
        }
      }
      rethrow;
    } catch (_) {
      throw const CatalogFailure(
        'No se pudieron cargar los datos. Inténtalo de nuevo.',
      );
    }
  }

  Future<void> initialize() async {
    await Future.wait([refreshHome(), refreshBrands()]);
  }

  void _authChanged() {
    if (_lastToken == token) return;
    _lastToken = token;
    _retryAt = null;
    home = null;
    unawaited(refreshHome());
  }

  Future<void> refreshHome() async {
    if (_disposed) return;
    final version = ++_version;
    loading = true;
    homeError = null;
    notifyListeners();
    try {
      final value = await call((token) => repository.home(token: token));
      if (!_disposed && version == _version) home = value;
    } on CatalogFailure catch (e) {
      if (!_disposed && version == _version) homeError = e;
    } finally {
      if (!_disposed && version == _version) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refreshBrands() async {
    if (loadingBrands || _disposed) return;
    loadingBrands = true;
    brandsError = null;
    notifyListeners();
    try {
      final value = await call((_) => repository.brands());
      if (!_disposed) brands = value;
    } on CatalogFailure catch (e) {
      if (!_disposed) brandsError = e;
    } finally {
      if (!_disposed) {
        loadingBrands = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    auth.removeListener(_authChanged);
    super.dispose();
  }
}

class CatalogSessionController extends ChangeNotifier {
  CatalogSessionController(this.store, this.query) {
    store.auth.addListener(_authChanged);
    _token = store.token;
  }
  final StorefrontController store;
  ProductQuery query;
  List<Product> products = const [];
  int total = 0;
  Uri? next;
  SearchSuggestions suggestions = const SearchSuggestions();
  CatalogFailure? error, suggestionError;
  bool loading = false,
      loadingMore = false,
      suggesting = false,
      _disposed = false;
  int _version = 0, _suggestVersion = 0;
  String? _token;
  Timer? _timer;
  final _visited = <Uri>{};
  void _authChanged() {
    if (_token == store.token) return;
    _token = store.token;
    _timer?.cancel();
    _suggestVersion++;
    suggesting = false;
    suggestions = const SearchSuggestions();
    unawaited(refresh());
  }

  void search(String value) {
    _timer?.cancel();
    _version++;
    _suggestVersion++;
    query = query.copyWith(search: value);
    products = const [];
    total = 0;
    next = null;
    error = null;
    loading = true;
    suggestions = const SearchSuggestions();
    notifyListeners();
    _timer = Timer(const Duration(milliseconds: 350), () {
      unawaited(refresh());
      unawaited(loadSuggestions(value));
    });
  }

  Future<void> setQuery(ProductQuery value) {
    _timer?.cancel();
    _suggestVersion++;
    suggesting = false;
    suggestions = const SearchSuggestions();
    query = value;
    return refresh();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final version = ++_version;
    final requested = query;
    products = const [];
    total = 0;
    next = null;
    _visited.clear();
    loadingMore = false;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await store.call(
        (token) => store.repository.listing(requested, token: token),
      );
      if (!_disposed && version == _version) {
        products = page.products;
        total = page.total;
        next = page.next;
      }
    } on CatalogFailure catch (e) {
      if (!_disposed && version == _version) error = e;
    } finally {
      if (!_disposed && version == _version) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    if (_disposed || loading || loadingMore || next == null || error != null) {
      return;
    }
    final version = _version, pageUri = next!;
    if (!_visited.add(pageUri) || _visited.length > 1000) {
      next = null;
      error = const CatalogFailure('Actualiza el listado para continuar.');
      notifyListeners();
      return;
    }
    loadingMore = true;
    notifyListeners();
    try {
      final page = await store.call(
        (token) => store.repository.listing(query, next: pageUri, token: token),
      );
      if (!_disposed && version == _version) {
        final ids = products.map((p) => p.id).toSet();
        products = List.unmodifiable([
          ...products,
          ...page.products.where((p) => ids.add(p.id)),
        ]);
        next = page.next;
        total = page.total;
      }
    } on CatalogFailure catch (e) {
      if (!_disposed && version == _version) {
        _visited.remove(pageUri);
        error = e;
      }
    } finally {
      if (!_disposed && version == _version) {
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<void> retry() async {
    if (products.isEmpty) {
      await refresh();
    } else {
      error = null;
      await loadMore();
    }
  }

  Future<void> loadSuggestions(String value) async {
    if (_disposed) return;
    final version = ++_suggestVersion;
    suggesting = true;
    suggestionError = null;
    notifyListeners();
    try {
      final valueData = await store.call(
        (token) => store.repository.suggestions(value, token: token),
      );
      if (!_disposed && version == _suggestVersion) suggestions = valueData;
    } on CatalogFailure catch (e) {
      if (!_disposed && version == _suggestVersion) suggestionError = e;
    } finally {
      if (!_disposed && version == _suggestVersion) {
        suggesting = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    store.auth.removeListener(_authChanged);
    super.dispose();
  }
}
