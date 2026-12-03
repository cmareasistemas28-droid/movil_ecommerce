class ProductCategory {
  const ProductCategory({
    required this.id,
    required this.name,
    required this.description,
    this.slug,
  });

  final String id;
  final String name;
  final String description;
  final String? slug;
}
