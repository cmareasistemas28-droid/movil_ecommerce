import 'product_category.dart';
import 'product_subcategory.dart';
import 'product_subclass.dart';

class CategoryCatalog {
  CategoryCatalog({
    required List<ProductCategory> categories,
    required List<ProductSubcategory> subcategories,
    List<ProductSubclass> subclasses = const [],
  }) : categories = List.unmodifiable(categories),
       subcategories = List.unmodifiable(subcategories),
       subclasses = List.unmodifiable(subclasses) {
    final parents = categories.map((item) => item.id).toSet();
    final classes = subcategories.map((item) => item.id).toSet();
    if (parents.length != categories.length ||
        subcategories.map((item) => item.id).toSet().length !=
            subcategories.length ||
        subcategories.any((item) => !parents.contains(item.categoryId)) ||
        subclasses.map((item) => item.id).toSet().length != subclasses.length ||
        subclasses.any((item) => !classes.contains(item.classId))) {
      throw const FormatException('La jerarquía de categorías no es válida.');
    }
  }

  final List<ProductCategory> categories;
  final List<ProductSubcategory> subcategories;
  final List<ProductSubclass> subclasses;
}
