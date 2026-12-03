import '../../../../app/store/shop_controller.dart';
import '../../../products/domain/entities/product.dart';

enum HomeProductGroup {
  bestSellers('Productos más vendidos'),
  offers('Ofertas del día'),
  newest('Nuevos productos'),
  recommended('Recomendados para ti');

  const HomeProductGroup(this.title);
  final String title;
}

/// Uses the same injected catalog as Productos. No parallel demo data or prices.
class HomeCatalog {
  HomeCatalog(this.shop);
  final ShopController shop;

  /// Show different models in the compact preview; the full list keeps every SKU.
  List<Product> previewFor(HomeProductGroup group) {
    final models = <String>{};
    return productsFor(group)
        .where((product) {
          return models.add(product.specifications['Modelo'] ?? product.id);
        })
        .take(2)
        .toList();
  }

  List<Product> search(String query) {
    final words = query.trim().toLowerCase().split(RegExp(r'\s+'));
    return shop.products.where((product) {
      final searchable = [
        product.name,
        product.specifications['Marca'] ?? '',
        product.specifications['Fabricante'] ?? '',
        product.specifications['Modelo'] ?? '',
      ].join(' ').toLowerCase();
      return words.every(searchable.contains);
    }).toList();
  }

  List<Product> productsFor(HomeProductGroup group) {
    if (shop.storefront != null && group != HomeProductGroup.recommended) {
      final home = shop.storefront!.home;
      return switch (group) {
        HomeProductGroup.bestSellers => home?.featured ?? const [],
        HomeProductGroup.offers => home?.offers ?? const [],
        HomeProductGroup.newest => home?.newest ?? const [],
        _ => const [],
      };
    }
    final products = [...shop.products];
    final sourceOrder = {
      for (var i = 0; i < products.length; i++) products[i].id: i,
    };
    int ratingOrder(Product a, Product b) {
      if (a.isFeatured != b.isFeatured) return a.isFeatured ? -1 : 1;
      final rating = b.rating.compareTo(a.rating);
      return rating != 0
          ? rating
          : sourceOrder[a.id]!.compareTo(sourceOrder[b.id]!);
    }

    switch (group) {
      case HomeProductGroup.bestSellers:
        final sales = <String, int>{};
        for (final line in shop.orders.expand((order) => order.lines)) {
          sales.update(
            line.productId,
            (value) => value + line.quantity,
            ifAbsent: () => line.quantity,
          );
        }
        products.sort((a, b) {
          final count = (sales[b.id] ?? 0).compareTo(sales[a.id] ?? 0);
          return count != 0 ? count : ratingOrder(a, b);
        });
      case HomeProductGroup.offers:
        products.removeWhere((product) => !hasDiscount(product));
        products.sort(
          (a, b) => discountPercent(b).compareTo(discountPercent(a)),
        );
      case HomeProductGroup.newest:
        products.sort((a, b) {
          final date = (b.createdAt?.microsecondsSinceEpoch ?? 0).compareTo(
            a.createdAt?.microsecondsSinceEpoch ?? 0,
          );
          return date != 0
              ? date
              : sourceOrder[a.id]!.compareTo(sourceOrder[b.id]!);
        });
        return products;
      case HomeProductGroup.recommended:
        final interests = shop.products.where(
          (product) =>
              shop.isFavorite(product.id) ||
              shop.quantityOf(product.id) > 0 ||
              shop.reviewFor(product.id) != null ||
              shop.orders.any(
                (order) =>
                    order.lines.any((line) => line.productId == product.id),
              ),
        );
        final subcategories = interests
            .map((product) => product.subcategoryId)
            .toSet();
        final categories = interests
            .map((product) => shop.categoryFor(product).id)
            .toSet();
        int affinity(Product product) =>
            (subcategories.contains(product.subcategoryId) ? 2 : 0) +
            (categories.contains(shop.categoryFor(product).id) ? 1 : 0);
        products.sort((a, b) {
          final score = affinity(b).compareTo(affinity(a));
          return score != 0 ? score : ratingOrder(a, b);
        });
    }
    return products;
  }

  static bool hasDiscount(Product product) =>
      product.oldPriceCents != null &&
      product.oldPriceCents! > product.priceCents;

  static int discountPercent(Product product) => hasDiscount(product)
      ? ((product.oldPriceCents! - product.priceCents) *
                100 /
                product.oldPriceCents!)
            .floor()
      : 0;
}
