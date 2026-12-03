import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'dart:async';

import '../features/auth/domain/entities/auth_session.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/domain/repositories/google_identity.dart';
import '../features/auth/domain/repositories/session_storage.dart';
import '../features/auth/presentation/providers/auth_controller.dart';
import '../features/auth/presentation/providers/auth_scope.dart';

import '../features/products/data/repositories/empty_product_repository.dart';
import '../features/products/domain/repositories/product_repository.dart';
import '../features/products/domain/repositories/remote_product_repository.dart';
import '../features/categories/data/repositories/demo_category_repository.dart';
import '../features/categories/domain/repositories/remote_category_repository.dart';
import 'router/app_router.dart';
import 'store/shop_controller.dart';
import 'store/shop_scope.dart';
import 'store/customer_account.dart';
import 'theme/app_theme.dart';
import '../features/customer/domain/customer_models.dart';
import '../features/customer/presentation/customer_controller.dart';
import '../features/products/domain/catalog_models.dart';
import '../features/products/presentation/providers/storefront_controller.dart';
import '../features/returns/presentation/providers/return_draft_controller.dart';

class CibermaxApp extends StatefulWidget {
  const CibermaxApp({
    super.key,
    this.accountRepository,
    this.remoteCategories,
    this.remoteProducts,
    this.productRepository = const EmptyProductRepository(),
    this.productSubcategorySlugs = const {},
    this.authRepository,
    this.googleIdentity,
    this.sessionStorage,
    this.accountRepositoryForUser,
    this.customerRepository,
    this.catalogRepository,
  });
  final CustomerAccountRepository? accountRepository;
  final RemoteCategoryRepository? remoteCategories;
  final RemoteProductRepository? remoteProducts;
  final ProductRepository productRepository;
  final Map<String, String> productSubcategorySlugs;
  final AuthRepository? authRepository;
  final CustomerApiRepository? customerRepository;
  final ProductCatalogRepository? catalogRepository;
  final GoogleIdentity? googleIdentity;
  final SessionStorage? sessionStorage;
  final CustomerAccountRepository Function(AuthUser? user)?
  accountRepositoryForUser;

  @override
  State<CibermaxApp> createState() => _CibermaxAppState();
}

class _CibermaxAppState extends State<CibermaxApp> {
  late final _auth = AuthController(
    repository: widget.authRepository,
    googleIdentity: widget.googleIdentity,
    storage: widget.sessionStorage ?? MemorySessionStorage(),
  );
  String? _activeAccount;
  late final _returnDrafts = ReturnDraftController(_auth);
  late final CustomerController? _customer = widget.customerRepository == null
      ? null
      : CustomerController(auth: _auth, repository: widget.customerRepository!);
  late final StorefrontController? _storefront =
      widget.catalogRepository == null
      ? null
      : StorefrontController(widget.catalogRepository!, _auth);
  void _authChanged() {
    final key = _auth.user?.accountKey;
    if (key == _activeAccount) return;
    final clearSelections = _activeAccount != null;
    _activeAccount = key;
    if (widget.accountRepositoryForUser != null) {
      unawaited(
        _shop.useAccountRepository(
          widget.accountRepositoryForUser!(_auth.user),
          clearSelections: clearSelections,
        ),
      );
    }
  }

  late final _shop = ShopController(
    widget.productRepository,
    categoriesRepository: const DemoCategoryRepository(),
    accountRepository: widget.accountRepository,
    remoteCategories: widget.remoteCategories,
    remoteProducts: widget.remoteProducts,
    customer: _customer,
    storefront: _storefront,
    returnDrafts: _returnDrafts,
    productSubcategorySlugs: widget.productSubcategorySlugs,
  );

  @override
  void initState() {
    super.initState();
    _auth.addListener(_authChanged);
    unawaited(_auth.restore());
    if (_storefront != null) unawaited(_storefront.initialize());
    if (widget.remoteProducts != null) {
      unawaited(_shop.refreshProducts());
    } else if (widget.remoteCategories != null) {
      unawaited(_shop.refreshCategories());
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_authChanged);
    _shop.dispose();
    _storefront?.dispose();
    _customer?.dispose();
    _returnDrafts.dispose();
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthScope(
    controller: _auth,
    child: ShopScope(
      controller: _shop,
      child: MaterialApp(
        title: 'Cibermax',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.reference(),
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          overscroll: false,
          physics: const ClampingScrollPhysics(),
        ),
        locale: const Locale('es', 'PE'),
        supportedLocales: const [Locale('es', 'PE')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        initialRoute: AppRouter.splash,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    ),
  );
}
