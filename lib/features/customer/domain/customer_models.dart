import '../../addresses/domain/entities/customer_address.dart';
import '../../products/domain/entities/product.dart';
import '../../reviews/domain/entities/customer_review.dart';
import '../../products/domain/catalog_models.dart';

class CustomerApiFailure implements Exception {
  const CustomerApiFailure(
    this.message, {
    this.statusCode,
    this.fields = const {},
    this.retryAfter,
    this.documentsPending = false,
  });
  final String message;
  final int? statusCode;
  final Map<String, String> fields;
  final Duration? retryAfter;
  final bool documentsPending;
  @override
  String toString() => message;
}

class ApiPage<T> {
  const ApiPage(this.items, {this.next, this.total = 0});
  final List<T> items;
  final Uri? next;
  final int total;
}

int moneyCents(Object? value) {
  final match = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(value.toString());
  if (match == null) throw const FormatException('Monto inválido.');
  final fraction = (match.group(2) ?? '').padRight(3, '0');
  return int.parse(match.group(1)!) * 100 +
      int.parse(fraction.substring(0, 2)) +
      (int.parse(fraction[2]) >= 5 ? 1 : 0);
}

class DeliveryArea {
  const DeliveryArea({
    required this.ubigeo,
    required this.district,
    required this.costCents,
    required this.deliveryTime,
  });
  final String ubigeo, district, deliveryTime;
  final int costCents;
}

class AddressInput {
  const AddressInput({
    required this.street,
    required this.ubigeo,
    required this.contactName,
    required this.contactPhone,
    this.reference,
  });
  final String street, ubigeo, contactName, contactPhone;
  final String? reference;
  Map<String, Object?> toJson() => {
    'direccion': street.trim(),
    'ubigeo': ubigeo,
    'nombre_contacto': contactName.trim(),
    'telefono_contacto': contactPhone.trim(),
    'referencia': reference?.trim().isEmpty == true ? null : reference?.trim(),
  };
}

class FavoriteResult {
  const FavoriteResult(this.selected, this.count);
  final bool selected;
  final int count;
}

class ReviewSummary {
  const ReviewSummary({
    required this.state,
    required this.count,
    required this.average,
    required this.distribution,
    this.mine,
  });
  final String? state;
  final int count;
  final double average;
  final Map<int, int> distribution;
  final CustomerReview? mine;
  bool get canReview => state == 'puede';
}

class ProductReviewState {
  bool loading = false, loadingMore = false;
  int readVersion = 0;
  CustomerApiFailure? error;
  ReviewSummary? summary;
  List<CustomerReview> reviews = const [];
  Uri? next;
  final Set<Uri> visitedPages = {};
  bool get hasMore => next != null;
}

class ProductDetails {
  const ProductDetails(
    this.product,
    this.summary, {
    this.related = const [],
    this.trail = const [],
  });
  final Product product;
  final ReviewSummary summary;
  final List<Product> related;
  final List<CategoryTrailNode> trail;
}

class LegalDocument {
  const LegalDocument(this.body);
  final String body;
}

abstract interface class CustomerApiRepository {
  Future<List<DeliveryArea>> deliveryAreas();
  Future<List<CustomerAddress>> addresses(String token);
  Future<CustomerAddress> address(String token, String id);
  Future<CustomerAddress> saveAddress(
    String token,
    AddressInput input, {
    String? id,
  });
  Future<void> makePrimary(String token, String id);
  Future<void> deleteAddress(String token, String id);
  Future<ApiPage<Product>> favorites(String token, {Uri? next});
  Future<FavoriteResult> setFavorite(
    String token,
    String productId,
    bool selected,
  );
  Future<ProductDetails> productDetails(Product product, {String? token});
  Future<ApiPage<CustomerReview>> productReviews(Product product, {Uri? next});
  Future<ApiPage<CustomerReview>> myReviews(String token, {Uri? next});
  Future<CustomerReview> saveReview(
    String token,
    Product product,
    int rating,
    String comment, {
    bool editing = false,
  });
  Future<void> deleteReview(String token, String id);
  Future<List<LegalDocument>> legalDocuments(String token);
  Future<void> acceptLegalDocuments(String token);
}
