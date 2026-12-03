import 'dart:convert';
import 'package:cibermax_movil/features/products/data/repositories/api_storefront_repository.dart';
import 'package:cibermax_movil/features/products/domain/catalog_models.dart';
import 'package:cibermax_movil/features/categories/data/repositories/api_category_repository.dart';
import 'package:cibermax_movil/features/customer/data/api_customer_repository.dart';
import 'package:http/http.dart' as http;

Future<void> main() async {
  final client = http.Client();
  try {
    final repo = ApiStorefrontRepository(client: client);
    final tree = await ApiCategoryRepository(client:client).fetchCategories();
    final all = await repo.listing(const ProductQuery());
    final filtered = await repo.listing(const ProductQuery(categoryId:'91',brands:['1'],search:'HP',inStock:true,order:'precio_asc'));
    final suggestions = await repo.suggestions('HP');
    final home = await repo.home();
    final brands = await repo.brands();
    final p = all.products.first;
    final raw = await repo.productById(p.id);
    final details = await ApiCustomerRepository(client:client).productDetails(p);
    final reviews = await ApiCustomerRepository(client:client).productReviews(details.product);
    final page1uri=repo.base.resolve('productos?por_pagina=1&id_categoria=91');
    final page1=jsonDecode((await client.get(page1uri,headers:{'Accept':'application/json'})).body) as Map;
    final next=(page1['links'] as Map)['next'] as String?;
    final page2=next==null ? null : jsonDecode((await client.get(Uri.parse(next).replace(queryParameters:{...Uri.parse(next).queryParameters,'por_pagina':'1','id_categoria':'91'}),headers:{'Accept':'application/json'})).body) as Map;
    final image = details.product.primaryImage;
    final imageStatus = image == null ? null : (await client.head(Uri.parse(image))).statusCode;
    print(jsonEncode({
      'roots':tree.categories.length,'classes':tree.subcategories.length,'subclasses':tree.subclasses.length,
      'products':all.total,'filtered_hp':filtered.products.map((p)=>p.name).toList(),
      'suggestions':suggestions.products.length,'brands':brands.length,
      'newest':home.newest.length,'offers':home.offers.length,'featured':home.featured.length,
      'raw_gallery':raw.images.length,'detail_gallery':details.product.images.length,
      'trail':details.trail.map((e)=>e.name).toList(),'related':details.related.length,
      'review_state':details.summary.state,'reviews':reviews.items.length,
      'next_page_items':(page2?['data'] as List?)?.length,'image_http':imageStatus,
    }));
  } finally {client.close();}
}
