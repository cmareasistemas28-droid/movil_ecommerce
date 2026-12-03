class ProductSubclass {
  const ProductSubclass({
    required this.id,
    required this.classId,
    required this.name,
    this.slug,
  });

  final String id;
  final String classId;
  final String name;
  final String? slug;
}
