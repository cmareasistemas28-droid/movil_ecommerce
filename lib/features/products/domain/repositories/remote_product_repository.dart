import '../entities/product.dart';

abstract interface class RemoteProductRepository {
  Future<List<Product>> fetchProducts({List<String> categoryIds = const []});
}
