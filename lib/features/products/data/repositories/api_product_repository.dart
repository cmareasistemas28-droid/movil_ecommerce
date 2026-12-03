import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/entities/product.dart';
import '../../domain/repositories/remote_product_repository.dart';

class ApiProductRepository implements RemoteProductRepository {
  ApiProductRepository({
    this.client,
    Uri? endpoint,
    this.timeout = const Duration(seconds: 60),
  }) : endpoint = endpoint ?? Uri.parse(defaultEndpoint);

  static const defaultEndpoint =
      'https://ecomers-ciber-max-laravel.onrender.com/api/v1/productos';
  final http.Client? client;
  final Uri endpoint;
  final Duration timeout;

  @override
  Future<List<Product>> fetchProducts({
    List<String> categoryIds = const [],
  }) async {
    final transport = client ?? http.Client();
    try {
      // The current server's global pagination repeats IDs across pages.
      // Its supported id_categoria filter returns a complete category slice.
      final filters = categoryIds.isEmpty
          ? <String?>[null]
          : categoryIds.toSet().toList();
      final products = <Product>[];
      final ids = <String>{};
      for (var start = 0; start < filters.length; start += 4) {
        final end = start + 4 < filters.length ? start + 4 : filters.length;
        final batches = await Future.wait(
          filters.sublist(start, end).map((id) => _fetchPages(transport, id)),
          eagerError: false,
        );
        for (final batch in batches) {
          for (final product in batch) {
            if (!ids.add(product.id)) {
              throw const FormatException(
                'Hay productos con identificadores duplicados.',
              );
            }
            products.add(product);
          }
        }
      }
      return List.unmodifiable(products);
    } finally {
      if (client == null) transport.close();
    }
  }

  Future<List<Product>> _fetchPages(
    http.Client transport,
    String? categoryId,
  ) async {
    final products = <Product>[];
    final ids = <String>{};
    final visited = <Uri>{};
    Uri? next = categoryId == null
        ? endpoint
        : endpoint.replace(
            queryParameters: {
              ...endpoint.queryParameters,
              'id_categoria': categoryId,
            },
          );
    while (next != null) {
      if (!visited.add(next) ||
          visited.length > 1000 ||
          next.origin != endpoint.origin ||
          next.path != endpoint.path) {
        throw const FormatException('Paginación de productos no válida.');
      }
      final response = await transport
          .get(next, headers: {'Accept': 'application/json'})
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw http.ClientException(
          'No se pudieron cargar los productos.',
          next,
        );
      }
      final body = _object(jsonDecode(utf8.decode(response.bodyBytes)));
      if (body['data'] is! List) {
        throw const FormatException('La lista de productos no es válida.');
      }
      for (final item in body['data'] as List) {
        final data = _object(item);
        if (data['activo'] == false) continue;
        final subcategory = data['subcategoria'] == null
            ? null
            : _object(data['subcategoria']);
        if (subcategory?['activo'] == false) continue;
        final parent = subcategory?['categoria'] == null
            ? null
            : _object(subcategory!['categoria']);
        if (parent?['activo'] == false) continue;
        final product = _product(data);
        if (categoryId != null &&
            subcategory?['id_categoria_padre'] != null &&
            !product.categoryAncestorIds.contains(categoryId)) {
          throw const FormatException(
            'El producto pertenece a otra categoría.',
          );
        }
        if (!ids.add(product.id)) {
          throw const FormatException(
            'Hay productos con identificadores duplicados.',
          );
        }
        products.add(product);
      }
      final link = body['links'] == null
          ? null
          : _object(body['links'])['next'];
      if (link != null && link is! String) {
        throw const FormatException('Enlace de productos no válido.');
      }
      next = link == null || (link as String).isEmpty
          ? null
          : endpoint.resolve(link);
      if (next != null && categoryId != null) {
        next = next.replace(
          queryParameters: {
            ...next.queryParameters,
            'id_categoria': categoryId,
          },
        );
      }
    }
    return List.unmodifiable(products);
  }

  Product _product(Map<String, dynamic> data) {
    final id = _id(data['id_producto']);
    // Despite its name, id_categoria identifies the product's SUBcategory.
    final subcategoryId = _id(data['id_categoria']);
    final nested = data['subcategoria'];
    if (nested != null &&
        _id(_object(nested)['id_categoria']) != subcategoryId) {
      throw const FormatException('La subcategoría del producto no coincide.');
    }
    if (data['codigo_moneda'] != null && data['codigo_moneda'] != 'PEN') {
      throw const FormatException('La moneda del producto no es compatible.');
    }
    final basePrice = _money(data['precio_venta_con_igv']);
    final price = data['precio_final'] == null
        ? basePrice
        : _money(data['precio_final']);
    final brand = data['marca'] == null
        ? null
        : _object(data['marca'])['nombre'] as String?;
    final unit = data['unidad_medida'] == null
        ? null
        : _object(data['unidad_medida'])['nombre'] as String?;
    final name = data['nombre'];
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('El nombre del producto no es válido.');
    }
    final rawStock = data['stock_libre'];
    final stock = rawStock is num
        ? rawStock.toDouble()
        : double.tryParse('$rawStock');
    if (stock == null || !stock.isFinite || stock < 0) {
      throw const FormatException('El stock del producto no es válido.');
    }
    return Product(
      slug: data['slug'] as String?,
      id: id,
      name: name.trim(),
      subcategoryId: subcategoryId,
      categoryAncestorIds: _categoryAncestors(data),
      priceCents: price,
      oldPriceCents: basePrice > price ? basePrice : null,
      stock: stock.floor(),
      rating: 0,
      art: '',
      description: data['descripcion'] as String? ?? '',
      specifications: {
        if (brand != null && brand.isNotEmpty) 'Marca': brand,
        if (data['sku'] is String) 'SKU': data['sku'] as String,
        if (data['garantia_meses'] != null)
          'Garantía': '${data['garantia_meses']} meses',
        if (unit != null && unit.isNotEmpty) 'Unidad de medida': unit,
      },
      imageUrls: _images(data['imagen_principal']),
      isFeatured: data['es_destacado'] == true,
      createdAt: data['created_at'] is String
          ? DateTime.tryParse(data['created_at'] as String)
          : null,
    );
  }

  List<String> _categoryAncestors(Map<String, dynamic> data) {
    if (data['subcategoria'] == null) return const [];
    var node = _object(data['subcategoria']);
    final visited = <String>{_id(node['id_categoria'])};
    final ancestors = <String>[];
    while (true) {
      final parent = node['id_categoria_padre'] == null
          ? null
          : _id(node['id_categoria_padre']);
      if (parent != null) {
        if (visited.contains(parent)) {
          throw const FormatException(
            'La jerarquía del producto tiene un ciclo.',
          );
        }
        if (!ancestors.contains(parent)) ancestors.add(parent);
      }
      if (node['categoria'] == null) break;
      node = _object(node['categoria']);
      final id = _id(node['id_categoria']);
      if ((parent != null && parent != id) ||
          !visited.add(id) ||
          visited.length > 50) {
        throw const FormatException('La jerarquía del producto no es válida.');
      }
      if (!ancestors.contains(id)) ancestors.add(id);
    }
    return List.unmodifiable(ancestors);
  }

  List<String> _images(dynamic value) {
    if (value == null) return const [];
    final path = value is String ? value : _object(value)['url'];
    if (path == null) return const [];
    if (path is! String) {
      throw const FormatException('La imagen del producto no es válida.');
    }
    if (path.trim().isEmpty) return const [];
    final uri = endpoint.resolve(path);
    if ((uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) {
      throw const FormatException('La dirección de la imagen no es válida.');
    }
    return List.unmodifiable([uri.toString()]);
  }

  static Map<String, dynamic> _object(dynamic value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Respuesta de productos no válida.');
    }
    return value;
  }

  static String _id(dynamic value) {
    if (value is int && value > 0) return value.toString();
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException('Identificador de producto no válido.');
  }

  /// Parse currency as decimal digits; never calculate a discount a second time.
  static int _money(dynamic value) {
    final match = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch('$value');
    if (match == null) {
      throw const FormatException('Precio de producto no válido.');
    }
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    return int.parse(match.group(1)!) * 100 +
        int.parse(fraction.substring(0, 2)) +
        (fraction.length > 2 && int.parse(fraction[2]) >= 5 ? 1 : 0);
  }
}
