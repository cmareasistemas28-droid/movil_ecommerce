import 'entities/product.dart';

class CatalogFailure implements Exception {
  const CatalogFailure(this.message, {this.status, this.retryAfter});
  final String message;
  final int? status;
  final Duration? retryAfter;
  @override
  String toString() => message;
}

class ProductQuery {
  const ProductQuery({
    this.categoryId,
    this.search = '',
    this.brands = const [],
    this.barcode = '',
    this.featured = false,
    this.inStock = false,
    this.minDiscount = 0,
    this.minPriceCents,
    this.maxPriceCents,
    this.order = '',
  });
  final String? categoryId;
  final String search, barcode, order;
  final List<String> brands;
  final bool featured, inStock;
  final int minDiscount;
  final int? minPriceCents, maxPriceCents;
  int get activeFilters =>
      brands.length +
      (barcode.isEmpty ? 0 : 1) +
      (featured ? 1 : 0) +
      (inStock ? 1 : 0) +
      (minDiscount > 0 ? 1 : 0) +
      (minPriceCents != null || maxPriceCents != null ? 1 : 0) +
      (order.isEmpty ? 0 : 1);
  Map<String, dynamic> get parameters => {
    'por_pagina': '20',
    if (categoryId?.isNotEmpty == true) 'id_categoria': categoryId!,
    if (search.trim().isNotEmpty) 'buscar': search.trim(),
    if (brands.isNotEmpty) 'id_marca[]': brands,
    if (barcode.isNotEmpty) 'codigo_barras': barcode,
    if (featured) 'destacados': '1',
    if (inStock) 'con_stock': '1',
    if (minDiscount > 0) 'descuento_min': '$minDiscount',
    if (minPriceCents != null)
      'precio_min': (minPriceCents! / 100).toStringAsFixed(2),
    if (maxPriceCents != null)
      'precio_max': (maxPriceCents! / 100).toStringAsFixed(2),
    if (order.isNotEmpty) 'orden': order,
  };
  ProductQuery copyWith({String? categoryId, String? search}) => ProductQuery(
    categoryId: (categoryId ?? this.categoryId)?.isEmpty == true
        ? null
        : categoryId ?? this.categoryId,
    search: search ?? this.search,
    brands: brands,
    barcode: barcode,
    featured: featured,
    inStock: inStock,
    minDiscount: minDiscount,
    minPriceCents: minPriceCents,
    maxPriceCents: maxPriceCents,
    order: order,
  );
}

class ProductListing {
  const ProductListing(this.products, {this.total = 0, this.next});
  final List<Product> products;
  final int total;
  final Uri? next;
}

class ProductBrand {
  const ProductBrand(this.id, this.name, {this.logo, this.count = 0});
  final String id, name;
  final String? logo;
  final int count;
}

class CategoryTrailNode {
  const CategoryTrailNode(this.id, this.name);
  final String id, name;
}

class SearchSuggestions {
  const SearchSuggestions({
    this.products = const [],
    this.brands = const [],
    this.categories = const [],
    this.related = const [],
    this.popular = const [],
  });
  final List<Product> products;
  final List<String> brands, related, popular;
  final List<CategoryTrailNode> categories;
}

class StoreBanner {
  const StoreBanner(this.title, {this.image, this.link});
  final String title;
  final String? image, link;
}

class StoreBannerSection {
  const StoreBannerSection(this.title, this.banners, {this.columns = 1});
  final String title;
  final List<StoreBanner> banners;
  final int columns;
}

class StoreHome {
  const StoreHome({
    this.banners = const [],
    this.sections = const [],
    this.offers = const [],
    this.featured = const [],
    this.newest = const [],
    this.offersEnd,
  });
  final List<StoreBanner> banners;
  final List<StoreBannerSection> sections;
  final List<Product> offers, featured, newest;
  final DateTime? offersEnd;
}

abstract interface class ProductCatalogRepository {
  Future<ProductListing> listing(
    ProductQuery query, {
    Uri? next,
    String? token,
  });
  Future<Product> productById(String id, {String? token});
  Future<List<ProductBrand>> brands();
  Future<SearchSuggestions> suggestions(String query, {String? token});
  Future<StoreHome> home({String? token});
}
