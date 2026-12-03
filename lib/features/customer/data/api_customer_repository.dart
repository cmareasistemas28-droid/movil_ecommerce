import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../addresses/domain/entities/customer_address.dart';
import '../../products/domain/entities/product.dart';
import '../../reviews/domain/entities/customer_review.dart';
import '../domain/customer_models.dart';
import '../../products/data/product_api_mapper.dart';
import '../../products/domain/catalog_models.dart';

class ApiCustomerRepository implements CustomerApiRepository {
  ApiCustomerRepository({
    this.client,
    Uri? base,
    this.timeout = const Duration(seconds: 75),
  }) : base =
           base ??
           Uri.parse('https://ecomers-ciber-max-laravel.onrender.com/api/v1/');
  final http.Client? client;
  final Uri base;
  final Duration timeout;

  Future<Map<String, dynamic>> _request(
    String path, {
    String method = 'GET',
    String? token,
    Map<String, Object?>? body,
    Uri? page,
  }) async {
    final expected = base.resolve(path);
    final uri = page ?? expected;
    if (uri.origin != base.origin ||
        uri.path != expected.path ||
        uri.userInfo.isNotEmpty) {
      throw const CustomerApiFailure('La paginación recibida no es válida.');
    }
    final transport = client ?? http.Client();
    try {
      final request = http.Request(method, uri)
        ..headers.addAll({
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        });
      request.followRedirects = false;
      if (body != null) request.body = jsonEncode(body);
      final response = await (() async => http.Response.fromStream(
        await transport.send(request),
      ))().timeout(timeout);
      Map<String, dynamic> json = {};
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        /* An HTML error must not be shown as content. */
      }
      if (response.statusCode == 204) return {};
      if (response.statusCode >= 200 && response.statusCode < 300) return json;
      final fields = <String, String>{};
      if (json['errors'] case final Map errors) {
        for (final entry in errors.entries) {
          final value = entry.value;
          if (value is List && value.isNotEmpty && value.first is String) {
            fields[entry.key.toString()] = value.first as String;
          }
          if (value is String) fields[entry.key.toString()] = value;
        }
      }
      final retry = int.tryParse(response.headers['retry-after'] ?? '');
      throw CustomerApiFailure(
        json['message'] is String
            ? json['message'] as String
            : response.statusCode == 401
            ? 'Tu sesión ya no es válida. Inicia sesión otra vez.'
            : response.statusCode == 429
            ? 'Demasiadas solicitudes. Espera antes de reintentar.'
            : 'No se pudo completar la solicitud. Inténtalo de nuevo.',
        statusCode: response.statusCode,
        fields: fields,
        retryAfter: response.statusCode == 429
            ? Duration(seconds: retry == null || retry < 1 ? 60 : retry)
            : null,
        documentsPending:
            json['documentos_pendientes'] is List &&
            (json['documentos_pendientes'] as List).isNotEmpty,
      );
    } on TimeoutException {
      throw const CustomerApiFailure(
        'La tienda está tardando en responder. No se pudo confirmar la solicitud. Revisa tu conexión antes de reintentar.',
      );
    } on http.ClientException {
      throw const CustomerApiFailure(
        'No se pudo conectar con la tienda. Revisa tu conexión.',
      );
    } on FormatException {
      throw const CustomerApiFailure(
        'La tienda devolvió datos incompletos. Inténtalo de nuevo.',
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  T _decode<T>(T Function() parse) {
    try {
      return parse();
    } on CustomerApiFailure {
      rethrow;
    } catch (_) {
      throw const CustomerApiFailure(
        'La tienda devolvió datos incompletos. Inténtalo de nuevo.',
      );
    }
  }

  String _id(Object? value) {
    final text = value?.toString() ?? '';
    if (!RegExp(r'^[1-9]\d*$').hasMatch(text)) {
      throw const FormatException('Identificador inválido.');
    }
    return text;
  }

  List<Map<String, dynamic>> _list(Object? value) => _decode(() {
    if (value is! List) {
      throw const CustomerApiFailure(
        'La tienda devolvió una lista incompleta.',
      );
    }
    return value.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  });

  Map<String, dynamic> _data(Map<String, dynamic> body) {
    if (body['data'] is! Map) {
      throw const CustomerApiFailure('La tienda devolvió datos incompletos.');
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  ApiPage<T> _page<T>(
    Map<String, dynamic> json,
    String path,
    T Function(Map<String, dynamic>) parse,
    Uri? current,
  ) => _decode(() {
    final expected = base.resolve(path);
    final links = json['links'];
    final rawNext = links is Map ? links['next'] : null;
    final next = rawNext == null ? null : expected.resolve(rawNext.toString());
    if (next != null &&
        (next.origin != expected.origin ||
            next.path != expected.path ||
            next.userInfo.isNotEmpty ||
            next == (current ?? expected))) {
      throw const CustomerApiFailure('La paginación recibida no es válida.');
    }
    final meta = json['meta'];
    final items = _list(json['data']).map(parse).toList();
    return ApiPage(
      items,
      next: next,
      total: meta is Map
          ? (meta['total'] as num?)?.toInt() ?? items.length
          : items.length,
    );
  });

  CustomerAddress _address(Map<String, dynamic> j) => _decode(
    () => CustomerAddress(
      id: _id(j['id_direccion_envio']),
      department: 'Junín',
      province: 'Huancayo',
      district: j['distrito'] as String? ?? '',
      street: j['direccion'] as String,
      ubigeo: j['ubigeo'] as String,
      reference: j['referencia'] as String?,
      contactName: j['nombre_contacto'] as String,
      contactPhone: j['telefono_contacto'] as String,
      isPrimary: j['es_principal'] == true,
      hasCoverage: j['con_cobertura'] == true,
      shippingCents: j['costo_envio'] == null
          ? null
          : moneyCents(j['costo_envio']),
      deliveryTime: j['plazo_entrega'] as String?,
    ),
  );

  Product _product(Map<String, dynamic> j) => _decode(() {
    final specification = j['especificaciones'];
    final specs = <String, String>{
      if (specification is Map)
        for (final entry in specification.entries)
          entry.key.toString(): entry.value.toString(),
      if (j['marca'] is String) 'Marca': j['marca'] as String,
    };
    final images = <String>[];
    if (j['imagen'] is String) images.add(j['imagen'] as String);
    if (j['imagenes'] is List) {
      for (final item in j['imagenes'] as List) {
        final url = item is String
            ? item
            : item is Map
            ? item['url']
            : null;
        if (url is String && !images.contains(url)) images.add(url);
      }
    }
    final price = moneyCents(
      j['precio'] ?? j['precio_final'] ?? j['precio_venta_con_igv'],
    );
    final previous = j['precio_anterior'];
    return Product(
      id: _id(j['id_producto']),
      slug: j['slug'] as String?,
      name: j['nombre'] as String,
      subcategoryId: (j['id_subcategoria'] ?? j['id_categoria'] ?? '')
          .toString(),
      priceCents: price,
      oldPriceCents: previous == null || moneyCents(previous) <= price
          ? null
          : moneyCents(previous),
      stock: (j['stock'] as num?)?.toInt() ?? 0,
      rating: (j['valoracion_promedio'] as num?)?.toDouble() ?? 0,
      description: j['descripcion'] as String? ?? '',
      specifications: specs,
      art: '',
      imageUrls: images,
      createdAt: DateTime.tryParse(j['created_at']?.toString() ?? ''),
    );
  });

  String _slug(Product product) {
    final slug = product.slug;
    if (slug == null || slug.isEmpty) {
      throw const CustomerApiFailure(
        'No se pudo identificar la ficha de este producto. Actualiza el catálogo.',
      );
    }
    return Uri.encodeComponent(slug);
  }

  CustomerReview _review(Map<String, dynamic> j, {Product? product}) =>
      _decode(() {
        final summary = j['producto'] is Map
            ? Map<String, dynamic>.from(j['producto'] as Map)
            : <String, dynamic>{};
        return CustomerReview(
          id: _id(j['id_resena']),
          productId: (summary['id_producto'] ?? product?.id ?? '').toString(),
          productName: summary['nombre'] as String? ?? product?.name ?? '',
          productSlug: summary['slug'] as String? ?? product?.slug,
          productImage: summary['imagen'] as String? ?? product?.primaryImage,
          productActive: summary['activo'] != false,
          author: j['cliente'] as String?,
          rating: (j['valoracion'] as num).toInt(),
          comment: j['comentario'] as String,
          createdAt: DateTime.parse(j['created_at'] as String),
          updatedAt: DateTime.tryParse(j['updated_at']?.toString() ?? ''),
        );
      });

  @override
  Future<List<DeliveryArea>> deliveryAreas() async {
    final data = _data(await _request('tienda'));
    return _list(data['tarifas_envio'])
        .map(
          (j) => DeliveryArea(
            ubigeo: j['ubigeo'] as String,
            district: j['distrito'] as String,
            costCents: moneyCents(j['costo']),
            deliveryTime: j['plazo'] as String? ?? '',
          ),
        )
        .toList();
  }

  @override
  Future<List<CustomerAddress>> addresses(String token) async =>
      _list((await _request('cliente/direcciones', token: token))['data'])
          .map(_address)
          .toList();
  @override
  Future<CustomerAddress> address(String token, String id) async => _address(
    _data(
      await _request(
        'cliente/direcciones/${Uri.encodeComponent(id)}',
        token: token,
      ),
    ),
  );
  @override
  Future<CustomerAddress> saveAddress(
    String token,
    AddressInput input, {
    String? id,
  }) async => _address(
    _data(
      await _request(
        'cliente/direcciones${id == null ? '' : '/${Uri.encodeComponent(id)}'}',
        token: token,
        method: id == null ? 'POST' : 'PUT',
        body: input.toJson(),
      ),
    ),
  );
  @override
  Future<void> makePrimary(String token, String id) async {
    await _request(
      'cliente/direcciones/${Uri.encodeComponent(id)}/principal',
      token: token,
      method: 'PATCH',
    );
  }

  @override
  Future<void> deleteAddress(String token, String id) async {
    await _request(
      'cliente/direcciones/${Uri.encodeComponent(id)}',
      token: token,
      method: 'DELETE',
    );
  }

  @override
  Future<ApiPage<Product>> favorites(String token, {Uri? next}) async => _page(
    await _request(
      'cliente/favoritos?por_pagina=100',
      token: token,
      page: next,
    ),
    'cliente/favoritos?por_pagina=100',
    _product,
    next,
  );
  @override
  Future<FavoriteResult> setFavorite(
    String token,
    String productId,
    bool selected,
  ) async {
    try {
      final data = _data(
        await _request(
          selected
              ? 'cliente/favoritos'
              : 'cliente/favoritos/${Uri.encodeComponent(productId)}',
          token: token,
          method: selected ? 'POST' : 'DELETE',
          body: selected ? {'id_producto': int.parse(productId)} : null,
        ),
      );
      return FavoriteResult(
        data['favorito'] == true,
        (data['cantidad'] as num).toInt(),
      );
    } on CustomerApiFailure catch (error) {
      if (selected && error.statusCode == 409) {
        return const FavoriteResult(true, -1);
      }
      rethrow;
    }
  }

  @override
  Future<ProductDetails> productDetails(
    Product product, {
    String? token,
  }) async {
    var reference = product;
    if (reference.slug?.isNotEmpty != true) {
      final raw = _data(
        await _request(
          'productos/${Uri.encodeComponent(_decode(() => _id(product.id)))}',
          token: token,
        ),
      );
      reference = _decode(() => ProductApiMapper.parse(raw, base));
    }
    final data = _data(
      await _request('tienda/productos/${_slug(reference)}', token: token),
    );
    if (data['resenas'] is! Map) {
      throw const CustomerApiFailure(
        'La información de reseñas está incompleta.',
      );
    }
    final r = Map<String, dynamic>.from(data['resenas'] as Map);
    final distribution = r['distribucion'];
    if (data['producto'] is! Map) {
      throw const CustomerApiFailure('La ficha del producto está incompleta.');
    }
    final trail = _list(data['ruta_categorias'] ?? [])
        .map(
          (j) =>
              CategoryTrailNode(_id(j['id_categoria']), j['nombre'] as String),
        )
        .toList();
    final parsedProduct = _decode(
      () => ProductApiMapper.parse(
        Map<String, dynamic>.from(data['producto'] as Map),
        base,
        leafId: data['id_subcategoria']?.toString(),
        ancestors: trail.isEmpty
            ? null
            : trail.reversed.skip(1).map((n) => n.id).toList(),
      ),
    );
    if (parsedProduct.id != product.id) {
      throw const CustomerApiFailure(
        'La ficha recibida no corresponde al producto.',
      );
    }
    return _decode(
      () => ProductDetails(
        parsedProduct,
        ReviewSummary(
          state: r['estado'] as String?,
          count: (r['cantidad'] as num).toInt(),
          average: (r['promedio'] as num?)?.toDouble() ?? 0,
          distribution: {
            for (var star = 1; star <= 5; star++)
              star: distribution is Map
                  ? (distribution['$star'] as num?)?.toInt() ?? 0
                  : 0,
          },
          mine: r['mia'] is Map
              ? _review(
                  Map<String, dynamic>.from(r['mia'] as Map),
                  product: parsedProduct,
                )
              : null,
        ),
        related: List.unmodifiable(
          _list(data['relacionados'] ?? [])
              .map((j) => ProductApiMapper.parse(j, base)),
        ),
        trail: List.unmodifiable(trail),
      ),
    );
  }

  @override
  Future<ApiPage<CustomerReview>> productReviews(
    Product product, {
    Uri? next,
  }) async {
    final path = 'tienda/productos/${_slug(product)}/resenas';
    return _page(
      await _request(path, page: next),
      path,
      (j) => _review(j, product: product),
      next,
    );
  }

  @override
  Future<ApiPage<CustomerReview>> myReviews(String token, {Uri? next}) async =>
      _page(
        await _request('cliente/resenas', token: token, page: next),
        'cliente/resenas',
        _review,
        next,
      );
  @override
  Future<CustomerReview> saveReview(
    String token,
    Product product,
    int rating,
    String comment, {
    bool editing = false,
  }) async => _review(
    _data(
      await _request(
        'cliente/productos/${_slug(product)}/resenas',
        token: token,
        method: editing ? 'PUT' : 'POST',
        body: {'valoracion': rating, 'comentario': comment.trim()},
      ),
    ),
    product: product,
  );
  @override
  Future<void> deleteReview(String token, String id) async {
    await _request(
      'cliente/resenas/${Uri.encodeComponent(id)}',
      token: token,
      method: 'DELETE',
    );
  }

  @override
  Future<List<LegalDocument>> legalDocuments(String token) async => _list(
    _data(await _request('cliente/documentos', token: token))['pendientes'],
  ).map((j) => LegalDocument(j['cuerpo'] as String)).toList();
  @override
  Future<void> acceptLegalDocuments(String token) async {
    await _request(
      'cliente/documentos/aceptar',
      token: token,
      method: 'POST',
      body: {'acepta_terminos': true},
    );
  }
}
