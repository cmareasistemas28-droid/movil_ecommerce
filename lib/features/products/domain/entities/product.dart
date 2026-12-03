class Product {
  const Product({
    required this.id,
    required this.name,
    required this.subcategoryId,
    required this.priceCents,
    required this.rating,
    required this.description,
    required this.specifications,
    required this.art,
    this.oldPriceCents,
    this.stock = 12,
    this.imageAssets = const [],
    this.imageUrls = const [],
    this.createdAt,
    this.isFeatured = false,
    this.slug,
    this.categoryAncestorIds = const [],
    this.features = const [],
    this.brandId,
    this.barcode,
    this.serverFavorite,
    this.discountLabel,
    this.imageLabels = const {},
  });

  final String id;
  final String? slug;
  final String name;
  final String subcategoryId;

  /// API ancestors from the nearest parent to the root. The product keeps its
  /// original leaf ID even when the catalog displays fewer taxonomy levels.
  final List<String> categoryAncestorIds;
  final List<String> features;
  final String? brandId, barcode, discountLabel;
  final bool? serverFavorite;
  final Map<String, String> imageLabels;
  final int priceCents;
  final int? oldPriceCents;
  final double rating;
  final String description;
  final Map<String, String> specifications;
  final String art;
  final int stock;
  final List<String> imageAssets;
  final List<String> imageUrls;
  final DateTime? createdAt;
  final bool isFeatured;

  List<String> get images => imageUrls.isNotEmpty ? imageUrls : imageAssets;
  String? get primaryImage =>
      images.firstOrNull ??
      (art.isEmpty ? null : 'assets/images/products/$art.png');
}
