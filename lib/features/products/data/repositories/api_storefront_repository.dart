import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/catalog_models.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/remote_product_repository.dart';
import '../product_api_mapper.dart';

class ApiStorefrontRepository
    implements ProductCatalogRepository, RemoteProductRepository {
  ApiStorefrontRepository({
    this.client,
    Uri? base,
    this.timeout = const Duration(seconds: 75),
  }) : base =
           base ??
           Uri.parse('https://ecomers-ciber-max-laravel.onrender.com/api/v1/');
  final http.Client? client;
  final Uri base;
  final Duration timeout;

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, dynamic> query = const {},
    Uri? page,
    String? token,
  }) async {
    final expected = base.resolve(path);
    final uri = (page ?? expected).replace(
      queryParameters: {...?page?.queryParametersAll, ...query},
    );
    if (uri.origin != base.origin ||
        uri.path != expected.path ||
        uri.userInfo.isNotEmpty) {
      throw const CatalogFailure('La paginación recibida no es válida.');
    }
    final transport = client ?? http.Client();
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
      final result = await (() async => http.Response.fromStream(
        await transport.send(request),
      ))().timeout(timeout);
      Map<String, dynamic>? body;
      try {
        final value = jsonDecode(utf8.decode(result.bodyBytes));
        if (value is Map<String, dynamic>) body = value;
      } on FormatException {
        /* Proxy errors may be HTML. */
      }
      if (result.statusCode != 200) {
        final retry = int.tryParse(result.headers['retry-after'] ?? '') ?? 60;
        throw CatalogFailure(
          body?['message'] is String
              ? body!['message'] as String
              : 'No se pudo cargar la tienda. Inténtalo de nuevo.',
          status: result.statusCode,
          retryAfter: result.statusCode == 429
              ? Duration(seconds: retry.clamp(1, 3600))
              : null,
        );
      }
      if (body == null) throw const FormatException('Respuesta inválida.');
      return body;
    } on TimeoutException {
      throw const CatalogFailure(
        'La tienda está tardando en responder. Vuelve a intentarlo.',
      );
    } on http.ClientException {
      throw const CatalogFailure(
        'No se pudo conectar con la tienda. Revisa tu conexión.',
      );
    } on FormatException {
      throw const CatalogFailure(
        'La tienda devolvió información incompleta. Inténtalo de nuevo.',
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  T _parse<T>(T Function() read) {
    try {
      return read();
    } on CatalogFailure {
      rethrow;
    } catch (_) {
      throw const CatalogFailure(
        'La tienda devolvió información incompleta. Inténtalo de nuevo.',
      );
    }
  }

  Map<String, dynamic> _data(Map<String, dynamic> body) =>
      _parse(() => Map<String, dynamic>.from(body['data'] as Map));
  List<Map<String, dynamic>> _rows(Object? data) => _parse(
    () =>
        (data as List).map((j) => Map<String, dynamic>.from(j as Map)).toList(),
  );
  Product _product(Map<String, dynamic> j) =>
      _parse(() => ProductApiMapper.parse(j, base));
  Uri? _next(Map<String, dynamic> body, String path, Uri? current) {
    final raw = (body['links'] as Map?)?['next'];
    if (raw == null) return null;
    final expected = base.resolve(path),
        uri = base.resolve(path).resolve(raw as String);
    if (uri.origin != base.origin ||
        uri.path != expected.path ||
        uri.userInfo.isNotEmpty ||
        uri == current) {
      throw const CatalogFailure('La paginación recibida no es válida.');
    }
    return uri;
  }

  @override
  Future<ProductListing> listing(
    ProductQuery query, {
    Uri? next,
    String? token,
  }) async {
    final body = await _get(
      'productos',
      query: query.parameters,
      page: next,
      token: token,
    );
    return _parse(
      () => ProductListing(
        List.unmodifiable(
          _rows(body['data']).where((j) => j['activo'] != false).map(_product),
        ),
        total: (body['meta'] as Map?)?['total'] is num
            ? ((body['meta'] as Map)['total'] as num).toInt()
            : (body['data'] as List).length,
        next: _next(body, 'productos', next),
      ),
    );
  }

  @override
  Future<List<Product>> fetchProducts({
    List<String> categoryIds = const [],
  }) async {
    final result = <String, Product>{};
    final seen = <Uri>{};
    Uri? next;
    do {
      final page = await listing(const ProductQuery(), next: next);
      for (final p in page.products) {
        result[p.id] = p;
      }
      next = page.next;
      if (next != null && (!seen.add(next) || seen.length > 1000)) {
        throw const CatalogFailure('La paginación de productos no es válida.');
      }
    } while (next != null);
    return List.unmodifiable(result.values);
  }

  @override
  Future<Product> productById(String id, {String? token}) async => _product(
    _data(
      await _get(
        'productos/${Uri.encodeComponent(ProductApiMapper.id(id))}',
        token: token,
      ),
    ),
  );
  @override
  Future<List<ProductBrand>> brands() async {
    final result = <String, ProductBrand>{};
    final visited = <Uri>{};
    Uri? next;
    do {
      final body = await _get(
        'marcas',
        query: {'por_pagina': '100'},
        page: next,
      );
      for (final j in _rows(body['data'])) {
        final id = ProductApiMapper.id(j['id_marca']);
        result[id] = _parse(
          () => ProductBrand(
            id,
            j['nombre'] as String,
            logo: ProductApiMapper.url(j['logo'], base),
            count: (j['productos'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      next = _parse(() => _next(body, 'marcas', next));
      if (next != null && (!visited.add(next) || visited.length > 1000)) {
        throw const CatalogFailure('La paginación de marcas no es válida.');
      }
    } while (next != null);
    return List.unmodifiable(result.values);
  }

  @override
  Future<SearchSuggestions> suggestions(String query, {String? token}) async {
    final data = _data(
      await _get('tienda/sugerencias', query: {'q': query}, token: token),
    );
    List<String> strings(Object? v) =>
        List.unmodifiable((v as List? ?? []).whereType<String>());
    return _parse(
      () => SearchSuggestions(
        products: List.unmodifiable(
          _rows(data['productos'] ?? []).map(_product),
        ),
        brands: strings(data['marcas']),
        related: strings(data['relacionadas']),
        popular: strings(data['populares']),
        categories: List.unmodifiable(
          _rows(data['categorias'] ?? []).map(
            (j) => CategoryTrailNode(
              ProductApiMapper.id(j['id_categoria']),
              j['nombre'] as String,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Future<StoreHome> home({String? token}) async {
    final data = _data(await _get('tienda/inicio', token: token));
    List<Product> products(String key) =>
        List.unmodifiable(_rows(data[key] ?? []).map(_product));
    StoreBanner banner(Map<String, dynamic> j) => StoreBanner(
      j['titulo'] as String? ?? '',
      image: ProductApiMapper.url(j['imagen_movil'] ?? j['imagen'], base),
      link: j['enlace'] as String?,
    );
    return _parse(
      () => StoreHome(
        banners: List.unmodifiable(_rows(data['banners'] ?? []).map(banner)),
        sections: List.unmodifiable(
          _rows(data['secciones_banner'] ?? []).map(
            (j) => StoreBannerSection(
              j['titulo'] as String? ?? '',
              List.unmodifiable(_rows(j['banners'] ?? []).map(banner)),
              columns: (j['columnas'] as num?)?.toInt() ?? 1,
            ),
          ),
        ),
        offers: products('ofertas'),
        featured: products('destacados'),
        newest: products('recien_llegados'),
        offersEnd: DateTime.tryParse('${data['ofertas_terminan_en'] ?? ''}'),
      ),
    );
  }
}
