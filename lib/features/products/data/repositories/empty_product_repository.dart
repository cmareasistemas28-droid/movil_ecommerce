import '../../domain/entities/product.dart';
import '../../domain/repositories/product_repository.dart';

/// Keeps the storefront empty until a real product source is connected.
class EmptyProductRepository implements ProductRepository {
  const EmptyProductRepository();

  @override
  List<Product> getProducts() => const [];
}
