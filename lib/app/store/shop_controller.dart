import 'package:flutter/foundation.dart';

import 'dart:math' as math;
import 'dart:async';

import '../../features/cart/domain/entities/shopping_cart.dart';
import '../../features/categories/domain/entities/product_category.dart';
import '../../features/categories/domain/entities/product_subcategory.dart';
import '../../features/categories/domain/entities/product_subclass.dart';
import '../../features/categories/domain/repositories/remote_subclass_repository.dart';
import '../../features/categories/domain/repositories/category_repository.dart';
import '../../features/categories/domain/repositories/remote_category_repository.dart';
import '../../features/products/domain/entities/product.dart';
import '../../features/products/domain/repositories/product_repository.dart';
import '../../features/products/domain/repositories/remote_product_repository.dart';
import '../../features/addresses/domain/entities/customer_address.dart';
import '../../features/orders/domain/entities/customer_order.dart';
import '../../features/notifications/domain/entities/customer_notification.dart';
import '../../features/reviews/domain/entities/customer_review.dart';
import 'customer_account.dart';
import '../../features/customer/presentation/customer_controller.dart';
import '../../features/customer/domain/customer_models.dart';
import '../../features/products/presentation/providers/storefront_controller.dart';
import '../../features/returns/presentation/providers/return_draft_controller.dart';

class ShopController extends ChangeNotifier {
  ShopController(
    ProductRepository repository, {
    required CategoryRepository categoriesRepository,
    CustomerAccountRepository? accountRepository,
    RemoteCategoryRepository? remoteCategories,
    this.remoteProducts,
    this.customer,
    this.storefront,
    this.returnDrafts,
    Map<String, String> productSubcategorySlugs = const {},
  }) : _accountRepository =
           accountRepository ?? MemoryCustomerAccountRepository(),
       _remoteCategories = remoteCategories,
       _productSubcategorySlugs = Map.unmodifiable(productSubcategorySlugs),
       _products = List.unmodifiable(repository.getProducts()),
       _categories = List.unmodifiable(categoriesRepository.getCategories()),
       _subcategories = List.unmodifiable(
         categoriesRepository.getSubcategories(),
       ) {
    _account = _accountRepository.load();
    customer?.addListener(_customerChanged);
    storefront?.addListener(_customerChanged);
    returnDrafts?.addListener(_customerChanged);
    _categoriesById = {
      for (final category in categories) category.id: category,
    };
    _subcategoriesById = {
      for (final subcategory in subcategories) subcategory.id: subcategory,
    };
    if (_categoriesById.length != categories.length ||
        _subcategoriesById.length != subcategories.length) {
      throw ArgumentError(
        'Los identificadores de categorías y subcategorías deben ser únicos.',
      );
    }
    for (final subcategory in subcategories) {
      if (!_categoriesById.containsKey(subcategory.categoryId)) {
        throw ArgumentError(
          'La subcategoría ${subcategory.id} no tiene una categoría válida.',
        );
      }
    }
    for (final product in products) {
      if (!_subcategoriesById.containsKey(product.subcategoryId)) {
        throw ArgumentError(
          'El producto ${product.id} no tiene una subcategoría válida.',
        );
      }
    }
    if (remoteCategories != null) {
      // Keep demo product links privately until their remote IDs are available;
      // public filters must never mix demo categories with the API hierarchy.
      _categories = const [];
      _subcategories = const [];
    }
  }

  List<Product> _products;
  final CustomerController? customer;
  final StorefrontController? storefront;
  final ReturnDraftController? returnDrafts;
  void _customerChanged() {
    if (!_disposed) notifyListeners();
  }

  List<Product> get products => _products;
  final RemoteProductRepository? remoteProducts;
  bool _loadingProducts = false;
  bool get loadingProducts => _loadingProducts;
  String? _productsError;
  String? get productsError => _productsError;
  Future<void>? _productsRequest;

  Future<void> refreshProducts() {
    if (remoteProducts == null || _disposed) return Future.value();
    final pending = _productsRequest;
    if (pending != null) return pending;
    final completion = Completer<void>();
    _productsRequest = completion.future;
    unawaited(
      _loadProducts().then(
        completion.complete,
        onError: completion.completeError,
      ),
    );
    return completion.future;
  }

  Future<void> _loadProducts() async {
    _loadingProducts = true;
    _productsError = null;
    notifyListeners();
    try {
      // Resolve the remote hierarchy before exposing products to the UI.
      if (_remoteCategories != null) {
        await refreshCategories();
        if (_categoriesError != null) {
          throw StateError('Las categorías no están disponibles.');
        }
      }
      if (_disposed) return;
      final fetched = _remoteCategories != null && categories.isEmpty
          ? <Product>[]
          : await remoteProducts!.fetchProducts(
              categoryIds: categories.map((category) => category.id).toList(),
            );
      final validSubcategories = _remoteCategories == null
          ? _subcategoriesById.keys.toSet()
          : subcategories.map((item) => item.id).toSet();
      final ids = <String>{};
      for (final product in fetched) {
        if (!ids.add(product.id) ||
            (!validSubcategories.contains(product.subcategoryId) &&
                !product.categoryAncestorIds.any(
                  validSubcategories.contains,
                ))) {
          throw const FormatException(
            'La relación entre productos y subcategorías no es válida.',
          );
        }
      }
      if (_disposed) return;
      // Serialize catalog/cart changes with any checkout already in progress.
      await _enqueue(() async {
        if (_disposed) return;
        _products = List.unmodifiable(fetched);
        final current = {for (final product in products) product.id: product};
        for (final item in items) {
          final product = current[item.product.id];
          if (product == null) {
            _cart.remove(item.product.id);
          } else {
            _cart.setQuantity(
              product,
              math.min(item.quantity, availableStock(product)),
            );
          }
        }
      });
    } on FormatException {
      if (!_disposed) {
        _productsError = 'La información de los productos no coincide con las categorías de la tienda. Inténtalo de nuevo.';
      }
    } catch (_) {
      if (!_disposed) {
        _productsError = 'No se pudieron cargar los productos. Revisa tu conexión e inténtalo de nuevo.';
      }
    } finally {
      _loadingProducts = false;
      _productsRequest = null;
      if (!_disposed) notifyListeners();
    }
  }

  List<ProductCategory> _categories;
  List<ProductSubcategory> _subcategories;
  List<ProductCategory> get categories => _categories;
  List<ProductSubcategory> get subcategories => _subcategories;
  late final Map<String, ProductCategory> _categoriesById;
  late final Map<String, ProductSubcategory> _subcategoriesById;
  final RemoteCategoryRepository? _remoteCategories;
  final Map<String, String> _productSubcategorySlugs;
  Map<String, ProductSubcategory> _remoteSubcategoriesById = const {};
  Map<String, ProductSubcategory> _remoteSubcategoriesBySlug = const {};
  Map<String, ProductCategory> _remoteCategoriesById = const {};
  bool get usesRemoteCategories => _remoteCategories != null;
  bool _loadingCategories = false;
  bool get loadingCategories => _loadingCategories;
  String? _categoriesError;
  String? get categoriesError => _categoriesError;
  Future<void>? _categoriesRequest;
  final Map<String, List<ProductSubclass>> _subclasses = {};
  final Map<String, Future<void>> _subclassRequests = {};
  final Map<String, String> _subclassErrors = {};
  final Set<String> _loadingSubclasses = {};
  int _taxonomyVersion = 0;

  List<ProductSubclass> subclassesForClass(String classId) =>
      _subclasses[classId] ?? const [];
  bool hasLoadedSubclasses(String classId) => _subclasses.containsKey(classId);
  bool loadingSubclasses(String classId) =>
      _loadingSubclasses.contains(classId);
  String? subclassesError(String classId) => _subclassErrors[classId];

  Future<void> loadSubclasses(String classId, {bool refresh = false}) {
    if (_disposed || !subcategories.any((item) => item.id == classId)) {
      return Future.value();
    }
    final pending = _subclassRequests[classId];
    if (pending != null) return pending;
    if (!refresh && hasLoadedSubclasses(classId)) return Future.value();
    final source = _remoteCategories;
    final selected = subcategories.firstWhere((item) => item.id == classId);
    if (source is! RemoteSubclassRepository || !selected.hasSubclasses) {
      _subclasses[classId] = const [];
      return Future.value();
    }
    final version = _taxonomyVersion;
    _loadingSubclasses.add(classId);
    _subclassErrors.remove(classId);
    notifyListeners();
    return _subclassRequests[classId] = (() async {
      try {
        final list = await (source as RemoteSubclassRepository).fetchSubclasses(
          classId,
        );
        if (!_disposed && version == _taxonomyVersion) {
          _subclasses[classId] = List.unmodifiable(list);
        }
      } catch (_) {
        if (!_disposed && version == _taxonomyVersion) {
          _subclassErrors[classId] =
              'No se pudieron cargar las subclases. Inténtalo de nuevo.';
        }
      } finally {
        if (!_disposed && version == _taxonomyVersion) {
          _loadingSubclasses.remove(classId);
          _subclassRequests.remove(classId);
          notifyListeners();
        }
      }
    })();
  }

  Future<void> refreshCategories() {
    if (_remoteCategories == null || _disposed) return Future.value();
    final pending = _categoriesRequest;
    if (pending != null) return pending;
    final completion = Completer<void>();
    _categoriesRequest = completion.future;
    unawaited(
      _loadCategories().then(
        completion.complete,
        onError: completion.completeError,
      ),
    );
    return completion.future;
  }

  Future<void> _loadCategories() async {
    _loadingCategories = true;
    _categoriesError = null;
    notifyListeners();
    try {
      final catalog = await _remoteCategories!.fetchCategories();
      if (_disposed) return;
      _categories = catalog.categories;
      _subcategories = catalog.subcategories;
      _taxonomyVersion++;
      _subclasses.clear();
      _subclassRequests.clear();
      _subclassErrors.clear();
      _loadingSubclasses.clear();
      for (final item in catalog.subclasses) {
        _subclasses.putIfAbsent(item.classId, () => []).add(item);
      }
      for (final key in _subclasses.keys.toList()) {
        _subclasses[key] = List.unmodifiable(_subclasses[key]!);
      }
      // Keep last product links readable while a new taxonomy/catalog is loading.
      final retainLinks = remoteProducts != null && products.isNotEmpty;
      _remoteCategoriesById = {
        if (retainLinks) ..._remoteCategoriesById,
        for (final item in categories) item.id: item,
      };
      _remoteSubcategoriesById = {
        if (retainLinks) ..._remoteSubcategoriesById,
        for (final item in subcategories) item.id: item,
      };
      _remoteSubcategoriesBySlug = {
        if (retainLinks) ..._remoteSubcategoriesBySlug,
        for (final item in subcategories)
          if (item.slug != null) item.slug!: item,
      };
    } catch (_) {
      if (!_disposed) {
        _categoriesError = 'No se pudieron cargar las categorías. Revisa tu conexión e inténtalo de nuevo.';
      }
    } finally {
      _loadingCategories = false;
      _categoriesRequest = null;
      if (!_disposed) notifyListeners();
    }
  }

  final ShoppingCart _cart = ShoppingCart();
  final Set<String> _favorites = {};
  CustomerAccountRepository _accountRepository;
  Future<void> useAccountRepository(
    CustomerAccountRepository repository, {
    bool clearSelections = false,
  }) => _enqueue(() async {
    if (_disposed) return;
    final account = repository.load();
    _accountRepository = repository;
    _account = account;
    if (clearSelections) {
      _cart.clear();
      _favorites.clear();
    }
    notifyListeners();
  });
  late CustomerAccount _account;
  Future<void> _pending = Future.value();
  bool _checkoutPending = false;
  bool _disposed = false;
  bool get checkoutInProgress => _checkoutPending;
  bool get deliveryAddressReady =>
      selectedAddress != null &&
      (customer == null ||
          (customer!.authenticated &&
              !customer!.loadingAddresses &&
              customer!.addressesError == null));
  List<CustomerAddress> get addresses =>
      customer?.addresses ?? _account.addresses;
  List<CustomerOrder> get orders => _account.orders;
  List<CustomerNotification> get notifications => _account.notifications;
  List<CustomerReview> get reviews => customer?.reviews ?? _account.reviews;
  int get unreadNotificationCount =>
      notifications.where((item) => !item.isRead).length;
  CustomerAddress? get selectedAddress {
    if (customer != null) return customer!.selectedAddress;
    for (final address in addresses) {
      if (address.id == _account.selectedAddressId) return address;
    }
    return null;
  }

  CustomerOrder orderById(String id) =>
      orders.firstWhere((order) => order.id == id);
  CustomerReview? reviewFor(String productId) {
    if (customer != null) return customer!.reviewFor(productId);
    for (final review in reviews) {
      if (review.productId == productId) return review;
    }
    return null;
  }

  int availableStock(Product product) => math.max(
    0,
    product.stock -
        (customer != null
            ? 0
            : orders
                  .expand((order) => order.lines)
                  .where((line) => line.productId == product.id)
                  .fold<int>(0, (sum, line) => sum + line.quantity)),
  );

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }

  Future<void> _commit(CustomerAccount next) async {
    await _accountRepository.save(next);
    _account = next;
    if (!_disposed) notifyListeners();
  }

  Future<CustomerAddress> saveAddress({
    String? id,
    required String department,
    required String province,
    required String district,
    required String street,
    String? ubigeo,
    String? reference,
    String? contactName,
    String? contactPhone,
  }) {
    if (customer != null) {
      return customer!.saveAddress(
        AddressInput(
          street: street,
          ubigeo: ubigeo ?? '',
          reference: reference,
          contactName: contactName ?? '',
          contactPhone: contactPhone ?? '',
        ),
        id: id,
      );
    }
    return _enqueue(() async {
      final fields = [
        department,
        province,
        district,
        street,
      ].map((value) => value.trim()).toList();
      if (fields.any((value) => value.isEmpty) ||
          fields.any((value) => value.length > 200)) {
        throw ArgumentError(
          'Completa departamento, provincia, distrito y dirección.',
        );
      }
      if (id != null && !addresses.any((address) => address.id == id)) {
        throw StateError('La dirección ya no está disponible.');
      }
      final address = CustomerAddress(
        id: id ?? 'DIR-${_account.sequence}',
        department: fields[0],
        province: fields[1],
        district: fields[2],
        street: fields[3],
      );
      final next = id == null
          ? [...addresses, address]
          : addresses.map((item) => item.id == id ? address : item).toList();
      await _commit(
        _account.copyWith(
          addresses: next,
          selectedAddressId: selectedAddress == null ? address.id : null,
          sequence: id == null ? _account.sequence + 1 : null,
        ),
      );
      return address;
    });
  }

  Future<void> selectAddress(String id) {
    if (customer != null) return customer!.selectAddress(id);
    return _enqueue(() async {
      if (!addresses.any((address) => address.id == id)) {
        throw StateError('Selecciona una dirección guardada.');
      }
      await _commit(_account.copyWith(selectedAddressId: id));
    });
  }

  Future<void> deleteAddress(String id) {
    if (customer != null) return customer!.deleteAddress(id);
    return _enqueue(() async {
      final next = addresses.where((address) => address.id != id).toList();
      await _commit(
        _account.copyWith(
          addresses: next,
          selectedAddressId: selectedAddress?.id == id && next.isNotEmpty
              ? next.first.id
              : null,
          clearSelectedAddress: next.isEmpty,
        ),
      );
    });
  }

  Future<CustomerOrder> placeOrder() {
    if (_checkoutPending) {
      return Future.error(StateError('El pedido ya se está procesando.'));
    }
    _checkoutPending = true;
    notifyListeners();
    return _enqueue(() async {
      try {
        if (items.isEmpty) throw StateError('Tu carrito está vacío.');
        final address = selectedAddress;
        if (address == null) {
          throw StateError('Selecciona una dirección de entrega.');
        }
        if (!deliveryAddressReady) {
          throw StateError(
            'Actualiza y selecciona una dirección de entrega disponible.',
          );
        }
        if (items.any((item) => item.quantity > availableStock(item.product))) {
          throw StateError('Revisa las cantidades disponibles de tu carrito.');
        }
        final now = DateTime.now().toUtc();
        final order = CustomerOrder(
          id: 'CM-${_account.sequence.toString().padLeft(6, '0')}',
          createdAt: now,
          address: address,
          lines: items.map(OrderLine.fromCart).toList(),
          shippingCents: shippingCents,
          events: [OrderEvent(OrderStatus.received, now)],
        );
        final notice = CustomerNotification(
          id: '${order.id}-received',
          orderId: order.id,
          title: 'Pedido realizado',
          message: 'Tu pedido ${order.id} se realizó con éxito.',
          createdAt: now,
        );
        await _commit(
          _account.copyWith(
            orders: [order, ...orders],
            notifications: [notice, ...notifications],
            sequence: _account.sequence + 1,
          ),
        );
        _cart.clear();
        return order;
      } finally {
        _checkoutPending = false;
        if (!_disposed) notifyListeners();
      }
    });
  }

  Future<void> updateOrderStatus(String id, OrderStatus status) =>
      _enqueue(() async {
        final order = orderById(id);
        if (order.status == status) return;
        if (status.index < order.status.index) {
          throw StateError('El estado del pedido no puede retroceder.');
        }
        final now = DateTime.now().toUtc();
        final notice = CustomerNotification(
          id: '$id-${status.name}',
          orderId: id,
          title: status.label,
          message: 'Tu pedido $id: ${status.label.toLowerCase()}.',
          createdAt: now,
        );
        await _commit(
          _account.copyWith(
            orders: orders
                .map(
                  (item) =>
                      item.id == id ? order.withStatus(status, now) : item,
                )
                .toList(),
            notifications: [notice, ...notifications],
          ),
        );
      });
  Future<void> markNotificationRead(String id) => _enqueue(() async {
    await _commit(
      _account.copyWith(
        notifications: notifications
            .map((item) => item.id == id ? item.read() : item)
            .toList(),
      ),
    );
  });
  Future<void> markAllNotificationsRead() => _enqueue(() async {
    await _commit(
      _account.copyWith(
        notifications: notifications.map((item) => item.read()).toList(),
      ),
    );
  });
  Future<void> saveReview({
    required String productId,
    required int rating,
    required String comment,
  }) {
    if (customer != null) {
      final product =
          [
            ...products,
            ...customer!.favoriteProducts,
            ...customer!.reviews
                .where((r) => r.productId == productId)
                .map((r) => customer!.detailedProduct(r.productId))
                .whereType<Product>(),
          ].where((p) => p.id == productId).firstOrNull ??
          customer!.detailedProduct(productId);
      if (product == null) {
        return Future.error(
          const CustomerApiFailure(
            'Actualiza la ficha del producto antes de guardar.',
          ),
        );
      }
      return customer!.saveReview(product, rating, comment);
    }
    return _enqueue(() async {
      final product = products.firstWhere((product) => product.id == productId);
      if (rating < 1 ||
          rating > 5 ||
          comment.trim().length < 3 ||
          comment.trim().length > 1000) {
        throw ArgumentError(
          'Elige de 1 a 5 estrellas y escribe una reseña de 3 a 1000 caracteres.',
        );
      }
      final review = CustomerReview(
        productId: productId,
        productName: product.name,
        rating: rating,
        comment: comment.trim(),
        createdAt: DateTime.now().toUtc(),
      );
      await _commit(
        _account.copyWith(
          reviews: [
            review,
            ...reviews.where((item) => item.productId != productId),
          ],
        ),
      );
    });
  }

  Future<void> deleteReview(String productId) {
    if (customer != null) return customer!.deleteReview(productId);
    return _enqueue(() async {
      await _commit(
        _account.copyWith(
          reviews: reviews
              .where((review) => review.productId != productId)
              .toList(),
        ),
      );
    });
  }

  List<CartItem> get items => _cart.items;
  int get cartCount => _cart.count;
  int get subtotalCents => _cart.subtotalCents;
  int get shippingCents => customer == null
      ? _cart.shippingCents
      : selectedAddress?.shippingCents ?? 0;
  int get totalCents => subtotalCents + shippingCents;
  int quantityOf(String id) => _cart.quantityOf(id);
  bool isFavorite(String id) =>
      customer?.isFavorite(id) ?? _favorites.contains(id);

  ProductSubcategory subcategoryFor(Product product) =>
      _remoteSubcategoriesById[product.subcategoryId] ??
      product.categoryAncestorIds
          .map((id) => _remoteSubcategoriesById[id])
          .nonNulls
          .firstOrNull ??
      _remoteSubcategoriesBySlug[_productSubcategorySlugs[product
          .subcategoryId]] ??
      _subcategoriesById[product.subcategoryId]!;
  ProductCategory categoryFor(Product product) {
    final id = subcategoryFor(product).categoryId;
    for (final category in categories) {
      if (category.id == id) return category;
    }
    return _remoteCategoriesById[id] ?? _categoriesById[id]!;
  }

  List<ProductSubcategory> subcategoriesForCategory(String categoryId) =>
      List.unmodifiable(
        subcategories.where(
          (subcategory) => subcategory.categoryId == categoryId,
        ),
      );
  List<Product> productsForCategory(String categoryId) => List.unmodifiable(
    products.where((product) => categoryFor(product).id == categoryId),
  );
  List<Product> productsForSubcategory(String subcategoryId) =>
      List.unmodifiable(
        products.where(
          (product) => subcategoryFor(product).id == subcategoryId,
        ),
      );

  Future<void> toggleFavorite(String id, {Product? selectedProduct}) async {
    if (customer != null) {
      customer!.requireSession();
      final product =
          selectedProduct ??
          [
            ...products,
            ...customer!.favoriteProducts,
          ].where((p) => p.id == id).firstOrNull;
      if (product == null) {
        throw const CustomerApiFailure('El producto ya no está disponible.');
      }
      await customer!.toggleFavorite(product);
      return;
    }
    if (!_favorites.remove(id)) _favorites.add(id);
    notifyListeners();
  }

  void add(Product product, [int quantity = 1]) {
    if (_checkoutPending || quantity <= 0 || availableStock(product) == 0) {
      return;
    }
    _cart.setQuantity(
      product,
      math.min(quantityOf(product.id) + quantity, availableStock(product)),
    );
    notifyListeners();
  }

  void setQuantity(Product product, int quantity) {
    if (_checkoutPending) return;
    _cart.setQuantity(product, math.min(quantity, availableStock(product)));
    notifyListeners();
  }

  void remove(String id) {
    if (_checkoutPending) return;
    _cart.remove(id);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    customer?.removeListener(_customerChanged);
    storefront?.removeListener(_customerChanged);
    returnDrafts?.removeListener(_customerChanged);
    super.dispose();
  }
}
