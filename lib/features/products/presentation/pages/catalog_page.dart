import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/catalog_models.dart';
import '../providers/storefront_controller.dart';
import '../widgets/catalog_options_sheet.dart';
import '../widgets/catalog_suggestions.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../../shared/widgets/browse_products_button.dart';
import '../../../../shared/widgets/shop_surface.dart';
import '../../../cart/presentation/widgets/cart_button.dart';
import '../../../categories/presentation/widgets/category_load_status.dart';
import '../widgets/product_grid_sliver.dart';
import '../widgets/catalog_filter_row.dart';
import '../widgets/product_load_status.dart';
import '../../../favorites/presentation/pages/api_favorites_page.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    this.favorites = false,
    this.initialQuery = '',
    this.categoryId,
    this.subcategoryId,
    this.embedded = false,
    this.onExplore,
    this.subclassId,
    this.focusSearch = false,
    this.initialFilters,
  }) : assert(subcategoryId == null || categoryId != null),
       assert(subclassId == null || subcategoryId != null);
  final bool favorites;
  final String initialQuery;
  final String? categoryId;
  final String? subcategoryId;
  final bool embedded;
  final VoidCallback? onExplore;
  final String? subclassId;
  final bool focusSearch;
  final ProductQuery? initialFilters;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  late final _search = TextEditingController(
    text: widget.favorites ? '' : widget.initialQuery,
  );
  late String? _categoryId = widget.favorites ? null : widget.categoryId;
  late String? _subcategoryId = widget.favorites ? null : widget.subcategoryId;
  late String? _subclassId = widget.favorites ? null : widget.subclassId;
  final _searchFocus = FocusNode();
  CatalogSessionController? _remote;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_remoteChanged);
  }

  void _remoteChanged() {
    if (mounted) setState(() {});
  }

  void _queryChanged() {
    final remote = _remote;
    if (remote == null) return;
    _searchFocus.unfocus();
    remote.setQuery(
      remote.query.copyWith(
        categoryId: _subclassId ?? _subcategoryId ?? _categoryId ?? '',
        search: _search.text,
      ),
    );
  }

  void _searchChanged(String text) {
    if (_remote != null) {
      _remote!.search(text);
    } else {
      setState(() {});
    }
  }

  Future<void> _options() async {
    final remote = _remote;
    if (remote == null) return;
    _searchFocus.unfocus();
    final query = await showModalBottomSheet<ProductQuery>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          CatalogOptionsSheet(query: remote.query, store: remote.store),
    );
    if (mounted && query != null) await remote.setQuery(query);
  }

  void _chooseNode(String id) {
    final shop = ShopScope.of(context);
    final leaf = shop.subcategories
        .expand((e) => shop.subclassesForClass(e.id))
        .where((e) => e.id == id)
        .firstOrNull;
    final classId = leaf?.classId ?? id;
    final parent = shop.subcategories.where((e) => e.id == classId).firstOrNull;
    setState(() {
      _categoryId = parent?.categoryId ?? id;
      _subcategoryId = parent?.id;
      _subclassId = leaf?.id;
    });
    _queryChanged();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shop = ShopScope.of(context);
    if (!widget.favorites && _remote == null && shop.storefront != null) {
      _remote = CatalogSessionController(
        shop.storefront!,
        widget.initialFilters ??
            ProductQuery(
              categoryId: _subclassId ?? _subcategoryId ?? _categoryId,
              search: _search.text,
            ),
      )..addListener(_remoteChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _remote?.refresh();
        if (widget.focusSearch) _searchFocus.requestFocus();
      });
    }
    if (widget.favorites || _subcategoryId == null) return;
    final id = _subcategoryId!;
    if (!shop.subcategories.any(
      (item) => item.id == id && item.categoryId == _categoryId,
    )) {
      return;
    }
    if (!shop.hasLoadedSubclasses(id) &&
        !shop.loadingSubclasses(id) &&
        shop.subclassesError(id) == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _subcategoryId == id) shop.loadSubclasses(id);
      });
    }
  }

  @override
  void dispose() {
    _remote?.removeListener(_remoteChanged);
    _remote?.dispose();
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _selectCategory(String? id) {
    setState(() {
      _categoryId = id;
      _subcategoryId = null;
      _subclassId = null;
    });
    _queryChanged();
  }

  void _selectClass(String? id) {
    setState(() {
      _subcategoryId = id;
      _subclassId = null;
    });
    if (id != null) ShopScope.of(context).loadSubclasses(id);
    _queryChanged();
  }

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    if (widget.favorites && shop.customer != null) {
      return ApiFavoritesPage(onExplore: widget.onExplore);
    }
    final colors = Theme.of(context).colorScheme;
    final category = shop.categories
        .where((item) => item.id == _categoryId)
        .firstOrNull;
    final subcategory = shop.subcategories
        .where(
          (item) =>
              item.id == _subcategoryId &&
              (category != null && item.categoryId == category.id),
        )
        .firstOrNull;
    final selectedCategoryId = category?.id;
    final selectedSubcategoryId = subcategory?.id;
    final subcategories = shop.subcategoriesForCategory(category?.id ?? '');
    final subclasses = shop.subclassesForClass(subcategory?.id ?? '');
    final subclass = subclasses
        .where((item) => item.id == _subclassId)
        .firstOrNull;
    final selectedSubclassId = subclass?.id;
    final products =
        _remote?.products ??
        shop.products
            .where(
              (product) =>
                  (!widget.favorites || shop.isFavorite(product.id)) &&
                  (selectedCategoryId == null ||
                      shop.categoryFor(product).id == selectedCategoryId) &&
                  (selectedSubcategoryId == null ||
                      shop.subcategoryFor(product).id ==
                          selectedSubcategoryId) &&
                  (selectedSubclassId == null ||
                      product.subcategoryId == selectedSubclassId ||
                      product.categoryAncestorIds.contains(
                        selectedSubclassId,
                      )) &&
                  '${product.name} ${product.specifications['Marca'] ?? ''} ${shop.categoryFor(product).name} ${shop.subcategoryFor(product).name}'
                      .toLowerCase()
                      .contains(_search.text.toLowerCase().trim()),
            )
            .toList();
    final loading = _remote?.loading ?? shop.loadingProducts;
    final error =
        _remote?.error?.message ??
        (_remote == null ? shop.productsError : null);
    final total = _remote?.total ?? products.length;
    final searching = _search.text.trim().isNotEmpty || category == null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(
                widget.favorites
                    ? 'Mis favoritos'
                    : subcategory?.name ?? category?.name ?? 'Tienda Cibermax',
              ),
              actions: const [CartButton(), SizedBox(width: 12)],
            ),
      body: SafeArea(
        child: ShopWidth(
          child: RefreshIndicator(
            onRefresh: () async {
              if (_remote != null) {
                await _remote!.refresh();
              } else {
                await shop.refreshProducts();
              }
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              key: const Key('catalog-scroll'),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.favorites) ...[
                          BrowseProductsButton(onPressed: widget.onExplore),
                          const SizedBox(height: 16),
                        ],
                        if (!widget.favorites) ...[
                          if (!widget.embedded && category != null) ...[
                            Text(
                              subcategory == null
                                  ? category.name
                                  : '${category.name} / ${subcategory.name}',
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                            const SizedBox(height: 16),
                          ],
                          ShopSurface(
                            radius: 28,
                            padding: EdgeInsets.zero,
                            child: TextField(
                              controller: _search,
                              focusNode: _searchFocus,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(100),
                              ],
                              onTap: () =>
                                  _remote?.loadSuggestions(_search.text),
                              enableSuggestions: false,
                              autocorrect: false,
                              autofillHints: null,
                              enableIMEPersonalizedLearning: false,
                              smartDashesType: SmartDashesType.disabled,
                              smartQuotesType: SmartQuotesType.disabled,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) =>
                                  FocusScope.of(context).unfocus(),
                              onChanged: _searchChanged,
                              decoration: InputDecoration(
                                hintText: 'Buscar productos',
                                filled: true,
                                fillColor: colors.surface,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(28),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(28),
                                  borderSide: BorderSide.none,
                                ),
                                prefixIcon: const Icon(Icons.search, size: 20),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_remote != null)
                                      IconButton(
                                        tooltip: 'Filtrar y ordenar',
                                        onPressed: _options,
                                        icon: Badge(
                                          isLabelVisible:
                                              _remote!.query.activeFilters > 0,
                                          label: Text(
                                            '${_remote!.query.activeFilters}',
                                          ),
                                          child: const Icon(
                                            Icons.tune_rounded,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    IconButton(
                                      tooltip: 'Limpiar búsqueda',
                                      onPressed: () {
                                        _search.clear();
                                        _searchChanged('');
                                      },
                                      icon: const Icon(Icons.close, size: 18),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (_remote != null && _searchFocus.hasFocus)
                            CatalogSuggestions(
                              data: _remote!.suggestions,
                              onProduct: (p) {
                                _searchFocus.unfocus();
                                Navigator.pushNamed(
                                  context,
                                  '/product',
                                  arguments: p,
                                );
                              },
                              onSearch: (text) {
                                _search.text = text;
                                _searchChanged(text);
                              },
                              onCategory: _chooseNode,
                            ),
                          const CategoryLoadStatus(),
                          CatalogFilterLine(
                            label: 'Categorías',
                            child: CatalogFilterRow(
                              key: const Key('catalog-categories-row'),
                              keyPrefix: 'catalog-category',
                              options: [
                                (id: null, label: 'Todos'),
                                for (final category in shop.categories)
                                  (id: category.id, label: category.name),
                              ],
                              selectedId: selectedCategoryId,
                              onSelected: _selectCategory,
                            ),
                          ),
                          CatalogFilterLine(
                            label: 'Clases',
                            child: category == null
                                ? _filterHint(context, 'Elige una categoría')
                                : subcategories.isEmpty
                                ? _filterHint(context, 'Sin clases')
                                : CatalogFilterRow(
                                    key: const Key('catalog-subcategories-row'),
                                    keyPrefix: 'catalog-subcategory',
                                    options: [
                                      (id: null, label: 'Todos'),
                                      for (final subcategory in subcategories)
                                        (
                                          id: subcategory.id,
                                          label: subcategory.name,
                                        ),
                                    ],
                                    selectedId: selectedSubcategoryId,
                                    onSelected: _selectClass,
                                  ),
                          ),
                          CatalogFilterLine(
                            label: 'Subclases',
                            child: subcategory == null
                                ? _filterHint(context, 'Elige una clase')
                                : shop.loadingSubclasses(subcategory.id)
                                ? const SizedBox(
                                    height: 48,
                                    child: Center(
                                      child: LinearProgressIndicator(),
                                    ),
                                  )
                                : shop.subclassesError(subcategory.id) != null
                                ? TextButton.icon(
                                    onPressed: () => shop.loadSubclasses(
                                      subcategory.id,
                                      refresh: true,
                                    ),
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Reintentar'),
                                  )
                                : subclasses.isEmpty
                                ? _filterHint(
                                    context,
                                    subcategory.hasSubclasses &&
                                            !shop.hasLoadedSubclasses(
                                              subcategory.id,
                                            )
                                        ? 'Cargando…'
                                        : 'Sin subclases',
                                  )
                                : CatalogFilterRow(
                                    key: const Key('catalog-subclasses-row'),
                                    keyPrefix: 'catalog-subclass',
                                    options: [
                                      (id: null, label: 'Todos'),
                                      for (final item in subclasses)
                                        (id: item.id, label: item.name),
                                    ],
                                    selectedId: selectedSubclassId,
                                    onSelected: (id) {
                                      setState(() => _subclassId = id);
                                      _queryChanged();
                                    },
                                  ),
                          ),
                          if (subcategory != null &&
                              shop.subclassesError(subcategory.id) != null)
                            Text(
                              shop.subclassesError(subcategory.id)!,
                              style: TextStyle(color: colors.error),
                            ),
                          const SizedBox(height: 4),
                        ],
                        if (!widget.favorites && _remote == null)
                          const ProductLoadStatus(),
                        if (_remote != null && loading)
                          const LinearProgressIndicator(),
                        if (_remote != null && error != null) ...[
                          Text(error, style: TextStyle(color: colors.error)),
                          TextButton.icon(
                            onPressed: _remote!.retry,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                          ),
                        ],
                        Text(
                          loading && _remote != null
                              ? 'Cargando productos…'
                              : total == 1
                              ? '1 producto'
                              : '$total productos',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                if (products.isEmpty &&
                    !widget.favorites &&
                    (loading || error != null))
                  const SliverToBoxAdapter(child: SizedBox.shrink())
                else if (products.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      icon: widget.favorites
                          ? Icons.bookmark_border_rounded
                          : Icons.search_off,
                      title: widget.favorites
                          ? 'Guarda lo que te gusta'
                          : searching
                          ? 'No encontramos productos'
                          : 'Aún no hay productos',
                      message: widget.favorites
                          ? 'Toca el ícono de guardar de un producto para añadirlo aquí.'
                          : searching
                          ? 'Prueba con otra palabra o categoría.'
                          : 'Todavía no hay productos en esta ${subclass != null
                                ? 'subclase'
                                : subcategory == null
                                ? 'categoría'
                                : 'clase'}.',
                      action: subcategory == null
                          ? null
                          : TextButton(
                              onPressed: () => setState(() {
                                _subcategoryId = null;
                                _subclassId = null;
                                _search.clear();
                                _queryChanged();
                              }),
                              child: Text('Ver todos de ${category!.name}'),
                            ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: ProductGridSliver(
                      products: products,
                      compact: !widget.favorites,
                    ),
                  ),
                if (_remote?.next != null && !loading)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _remote!.loadingMore
                          ? const Center(child: CircularProgressIndicator())
                          : TextButton(
                              onPressed: error == null
                                  ? _remote!.loadMore
                                  : _remote!.retry,
                              child: const Text('Cargar más productos'),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterHint(BuildContext context, String text) => SizedBox(
    height: 48,
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
