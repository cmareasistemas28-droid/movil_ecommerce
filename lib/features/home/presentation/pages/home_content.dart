import 'package:flutter/material.dart';

import '../../../../app/router/instant_page_route.dart';
import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/reference_circle_button.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../categories/domain/entities/product_category.dart';
import '../../../categories/presentation/pages/categories_page.dart';
import '../../../categories/presentation/widgets/category_load_status.dart';
import '../../../notifications/presentation/pages/notifications_page.dart';
import '../../../products/presentation/pages/catalog_page.dart';
import '../../../products/presentation/widgets/product_grid_sliver.dart';
import '../../../products/presentation/widgets/product_load_status.dart';
import '../providers/home_catalog.dart';
import '../widgets/home_promotions.dart';
import '../widgets/home_search_field.dart';
import '../widgets/home_sections.dart';
import 'home_collection_page.dart';
import '../../../products/domain/catalog_models.dart';
import '../widgets/store_home_banners.dart';

class HomeContent extends StatefulWidget {
  const HomeContent({super.key, required this.onCart});
  final VoidCallback onCart;

  @override
  State<HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<HomeContent> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Widget page) {
    FocusManager.instance.primaryFocus?.unfocus();
    final theme = Theme.of(context);
    Navigator.of(context).push<void>(
      InstantPageRoute(
        builder: (_) => Theme(data: theme, child: page),
      ),
    );
  }

  void _collection(HomeProductGroup group) {
    if (ShopScope.of(context).storefront == null ||
        group == HomeProductGroup.recommended) {
      _open(HomeCollectionPage(group: group));
      return;
    }
    _open(
      CatalogPage(
        initialFilters: ProductQuery(
          featured: group == HomeProductGroup.bestSellers,
          minDiscount: group == HomeProductGroup.offers ? 1 : 0,
          order: group == HomeProductGroup.offers ? 'descuento' : '',
        ),
      ),
    );
  }

  void _category(ProductCategory category) =>
      _open(CatalogPage(categoryId: category.id));

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final catalog = HomeCatalog(shop);
    final searching = _search.text.trim().isNotEmpty;
    final results = searching ? catalog.search(_search.text) : null;
    return SafeArea(
      bottom: false,
      child: ShopWidth(
        child: RefreshIndicator(
          onRefresh: () async {
            await shop.storefront?.refreshHome();
            await shop.refreshProducts();
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            key: const PageStorageKey('home-scroll'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.asset(
                                  'assets/images/branding/ciber_max_logo.jpg',
                                  width: 136,
                                  height: 74,
                                  fit: BoxFit.contain,
                                  semanticLabel: 'Ciber-Max',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Badge(
                            isLabelVisible: shop.unreadNotificationCount > 0,
                            label: Text('${shop.unreadNotificationCount}'),
                            child: ReferenceCircleButton(
                              key: const Key('home-notifications'),
                              icon: Icons.notifications_none_rounded,
                              tooltip:
                                  'Notificaciones, ${shop.unreadNotificationCount} sin leer',
                              onPressed: () => _open(const NotificationsPage()),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Badge(
                            isLabelVisible: shop.cartCount > 0,
                            label: Text('${shop.cartCount}'),
                            child: ReferenceCircleButton(
                              key: const Key('home-cart'),
                              icon: Icons.shopping_cart_outlined,
                              tooltip:
                                  'Ver carrito, ${shop.cartCount} productos',
                              onPressed: widget.onCart,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      HomeSearchField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        onTap: shop.storefront == null
                            ? null
                            : () => _open(const CatalogPage(focusSearch: true)),
                      ),
                      const SizedBox(height: 20),
                      if (shop.storefront == null) const ProductLoadStatus(),
                      if (shop.storefront?.loading == true)
                        const LinearProgressIndicator(),
                      if (shop.storefront?.homeError != null) ...[
                        Text(shop.storefront!.homeError!.message),
                        TextButton(
                          onPressed: shop.storefront!.refreshHome,
                          child: const Text('Reintentar'),
                        ),
                      ],
                      if (!searching) ...[
                        if (shop.storefront != null) const StoreHomeBanners(),
                        if (shop.storefront == null)
                          HomePromotions(
                            offers: catalog.productsFor(
                              HomeProductGroup.offers,
                            ),
                            newest: catalog.productsFor(
                              HomeProductGroup.newest,
                            ),
                            onProduct: (product) => Navigator.pushNamed(
                              context,
                              '/product',
                              arguments: product,
                            ),
                            onNewest: () =>
                                _collection(HomeProductGroup.newest),
                          ),
                        HomeSectionHeading(
                          title: 'Categorías destacadas',
                          actionLabel: 'Ver todas',
                          actionKey: const Key('home-all-categories'),
                          onViewAll: () => _open(
                            Scaffold(
                              appBar: AppBar(
                                title: const Text('Todas las categorías'),
                              ),
                              body: const CategoriesPage(),
                            ),
                          ),
                        ),
                        HomeCategories(
                          categories: shop.categories.take(5).toList(),
                          onSelected: _category,
                        ),
                        const CategoryLoadStatus(),
                      ] else ...[
                        Text(
                          '${results!.length} ${results.length == 1 ? 'producto' : 'productos'}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ),
              if (searching) ...[
                if (results!.isEmpty &&
                    (shop.loadingProducts || shop.productsError != null))
                  const SliverToBoxAdapter(child: SizedBox.shrink())
                else if (results.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      icon: Icons.search_off,
                      title: 'No encontramos productos',
                      message: 'Prueba con otro nombre o marca.',
                      action: TextButton(
                        onPressed: () => setState(_search.clear),
                        child: const Text('Ver productos'),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    sliver: ProductGridSliver(products: results),
                  ),
              ] else ...[
                for (final group in HomeProductGroup.values.where(
                  (g) =>
                      shop.storefront == null ||
                      catalog.productsFor(g).isNotEmpty,
                )) ...[
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverToBoxAdapter(
                      child: HomeSectionHeading(
                        title:
                            group == HomeProductGroup.bestSellers &&
                                shop.storefront != null
                            ? 'Productos destacados'
                            : group.title,
                        actionKey: ValueKey('home-all-${group.name}'),
                        onViewAll: () => _collection(group),
                      ),
                    ),
                  ),
                  if (catalog.productsFor(group).isEmpty &&
                      !shop.loadingProducts &&
                      shop.productsError == null)
                    const SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          'Pronto habrá más productos en esta sección.',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: ProductGridSliver(
                        products: catalog.previewFor(group),
                      ),
                    ),
                ],
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(20, 24, 20, 28),
                  sliver: SliverToBoxAdapter(child: HomeBenefits()),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
