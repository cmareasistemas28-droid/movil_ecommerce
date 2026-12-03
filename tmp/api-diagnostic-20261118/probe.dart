import '../../lib/features/categories/data/repositories/api_category_repository.dart';
import '../../lib/features/products/data/repositories/api_product_repository.dart';
import '../../lib/features/customer/data/api_customer_repository.dart';

Future<void> main() async {
  final categories = await ApiCategoryRepository().fetchCategories();
  final products = await ApiProductRepository().fetchProducts(
    categoryIds: categories.categories.map((c) => c.id).toList(),
  );
  final valid = categories.subcategories.map((s) => s.id).toSet();
  final unresolved = products
      .where(
        (p) =>
            !valid.contains(p.subcategoryId) &&
            !p.categoryAncestorIds.any(valid.contains),
      )
      .length;
  final coverage = await ApiCustomerRepository().deliveryAreas();
  print(
    'categories=${categories.categories.length} subcategories=${categories.subcategories.length} products=${products.length} unresolved=$unresolved delivery_areas=${coverage.length}',
  );
}
