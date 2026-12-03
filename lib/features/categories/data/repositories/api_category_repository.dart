import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/entities/category_catalog.dart';
import '../../domain/entities/product_category.dart';
import '../../domain/entities/product_subcategory.dart';
import '../../domain/entities/product_subclass.dart';
import '../../domain/repositories/remote_category_repository.dart';
import '../../domain/repositories/remote_subclass_repository.dart';

class ApiCategoryRepository
    implements RemoteCategoryRepository, RemoteSubclassRepository {
  ApiCategoryRepository({
    this.client,
    Uri? endpoint,
    this.timeout = const Duration(seconds: 60),
  }) : endpoint = endpoint ?? Uri.parse(defaultEndpoint);

  static const defaultEndpoint =
      'https://ecomers-ciber-max-laravel.onrender.com/api/v1/categorias';
  final http.Client? client;
  final Uri endpoint;
  final Duration timeout;

  @override
  Future<CategoryCatalog> fetchCategories() async {
    final transport = client ?? http.Client();
    final categories = <ProductCategory>[];
    final subcategories = <ProductSubcategory>[];
    final subclasses = <ProductSubclass>[];
    final visited = <Uri>{};
    Uri? next = endpoint.replace(
      queryParameters: {
        ...endpoint.queryParameters,
        'arbol': '1',
        'por_pagina': '100',
      },
    );
    try {
      while (next != null) {
        if (!visited.add(next) ||
            visited.length > 100 ||
            next.origin != endpoint.origin ||
            next.path != endpoint.path) {
          throw const FormatException('Paginación de categorías no válida.');
        }
        final response = await transport
            .get(next, headers: {'Accept': 'application/json'})
            .timeout(timeout);
        if (response.statusCode != 200) {
          throw http.ClientException(
            'No se pudieron cargar las categorías.',
            next,
          );
        }
        final body = _object(jsonDecode(utf8.decode(response.bodyBytes)));
        for (final parent in _ordered(body['data'])) {
          if (parent['activo'] == false) continue;
          final id = _id(parent['id_categoria']);
          categories.add(
            ProductCategory(
              id: id,
              name: _name(parent['nombre']),
              description: parent['descripcion'] as String? ?? '',
              slug: parent['slug'] as String?,
            ),
          );
          for (final child in _ordered(
            parent['hijos'] ?? parent['subcategorias'] ?? const [],
          )) {
            if (child['activo'] == false) continue;
            if (child['id_categoria_padre'] != null &&
                _id(child['id_categoria_padre']) != id) {
              throw const FormatException(
                'La subcategoría no corresponde a su categoría.',
              );
            }
            subcategories.add(
              ProductSubcategory(
                id: _id(child['id_categoria']),
                categoryId: id,
                name: _name(child['nombre']),
                slug: child['slug'] as String?,
                hasSubclasses:
                    child['es_hoja'] == false ||
                    child['nivel'] == 2 ||
                    ((child['hijos'] ?? child['subcategorias']) is List &&
                        ((child['hijos'] ?? child['subcategorias']) as List)
                            .isNotEmpty),
              ),
            );
            if (child['hijos'] != null || child['subcategorias'] != null) {
              subclasses.addAll(
                _subclasses(
                  child['hijos'] ?? child['subcategorias'],
                  _id(child['id_categoria']),
                ),
              );
            }
          }
        }
        final link = body['links'] == null
            ? null
            : _object(body['links'])['next'];
        if (link != null && link is! String) {
          throw const FormatException('Enlace de paginación no válido.');
        }
        next = link == null || (link as String).isEmpty
            ? null
            : endpoint
                  .resolve(link)
                  .replace(
                    queryParameters: {
                      ...endpoint.resolve(link).queryParameters,
                      'arbol': '1',
                      'por_pagina': '100',
                    },
                  );
      }
      return CategoryCatalog(
        categories: categories,
        subcategories: subcategories,
        subclasses: subclasses,
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  @override
  Future<List<ProductSubclass>> fetchSubclasses(String classId) async {
    final transport = client ?? http.Client();
    final uri = endpoint.replace(
      path: '${endpoint.path}/${Uri.encodeComponent(classId)}',
      query: null,
    );
    try {
      final response = await transport
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('No se pudieron cargar las subclases.', uri);
      }
      final data = _object(
        _object(jsonDecode(utf8.decode(response.bodyBytes)))['data'],
      );
      if (_id(data['id_categoria']) != classId) {
        throw const FormatException(
          'Las subclases no corresponden a la clase seleccionada.',
        );
      }
      return data['activo'] == false
          ? const []
          : List.unmodifiable(
              _subclasses(data['hijos'] ?? data['subcategorias'], classId),
            );
    } finally {
      if (client == null) transport.close();
    }
  }

  static List<ProductSubclass> _subclasses(dynamic value, String classId) {
    final ids = <String>{};
    final result = <ProductSubclass>[];
    for (final child in _ordered(value)) {
      if (child['activo'] == false) continue;
      final id = _id(child['id_categoria']);
      if (!ids.add(id) ||
          id == classId ||
          (child['id_categoria_padre'] != null &&
              _id(child['id_categoria_padre']) != classId)) {
        throw const FormatException('La subclase no corresponde a su clase.');
      }
      result.add(
        ProductSubclass(
          id: id,
          classId: classId,
          name: _name(child['nombre']),
          slug: child['slug'] as String?,
        ),
      );
    }
    return result;
  }

  static Map<String, dynamic> _object(dynamic value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('La respuesta de categorías no es válida.');
    }
    return value;
  }

  static List<Map<String, dynamic>> _ordered(dynamic value) {
    if (value is! List) {
      throw const FormatException('Se esperaba una lista de categorías.');
    }
    final indexed = [
      for (var i = 0; i < value.length; i++)
        (index: i, data: _object(value[i])),
    ];
    indexed.sort((a, b) {
      final order = ((a.data['orden'] as num?) ?? 0).compareTo(
        (b.data['orden'] as num?) ?? 0,
      );
      return order == 0 ? a.index.compareTo(b.index) : order;
    });
    return indexed.map((item) => item.data).toList();
  }

  static String _id(dynamic value) {
    if (value is int && value > 0) return value.toString();
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException('Identificador de categoría no válido.');
  }

  static String _name(dynamic value) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw const FormatException('Nombre de categoría no válido.');
  }
}
