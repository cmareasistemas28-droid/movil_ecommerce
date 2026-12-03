class ProductSubcategory {
  const ProductSubcategory({
    required this.id,
    required this.categoryId,
    required this.name,
    this.slug,
    this.hasSubclasses = false,
  });

  final String id;
  final String categoryId;
  final String name;
  final String? slug;
  final bool hasSubclasses;
}
