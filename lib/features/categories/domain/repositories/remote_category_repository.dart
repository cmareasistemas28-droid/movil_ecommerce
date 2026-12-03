import '../entities/category_catalog.dart';

abstract interface class RemoteCategoryRepository {
  Future<CategoryCatalog> fetchCategories();
}
