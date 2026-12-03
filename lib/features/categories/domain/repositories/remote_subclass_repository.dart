import '../entities/product_subclass.dart';

abstract interface class RemoteSubclassRepository {
  Future<List<ProductSubclass>> fetchSubclasses(String classId);
}
