import '../domain/entities/product.dart';

abstract final class ProductApiMapper {
  static int money(Object? value) {
    final match = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch('$value');
    if (match == null) throw const FormatException('Precio inválido.');
    final fraction = (match[2] ?? '').padRight(2, '0');
    return int.parse(match[1]!) * 100 +
        int.parse(fraction.substring(0, 2)) +
        (fraction.length > 2 && int.parse(fraction[2]) >= 5 ? 1 : 0);
  }

  static String id(Object? value) {
    if (!RegExp(r'^[1-9]\d*$').hasMatch('$value')) {
      throw const FormatException('Identificador inválido.');
    }
    return '$value';
  }

  static String? url(Object? value, Uri base) {
    if (value == null || value == '') return null;
    if (value is! String) throw const FormatException('Imagen inválida.');
    final uri = base.resolve(value);
    return ['http', 'https'].contains(uri.scheme) &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri.toString()
        : null;
  }

  static Product parse(
    Map<String, dynamic> j,
    Uri base, {
    String? leafId,
    List<String>? ancestors,
  }) {
    final raw =
        j.containsKey('precio_final') || j.containsKey('precio_venta_con_igv');
    final price = money(
      raw ? j['precio_final'] ?? j['precio_venta_con_igv'] : j['precio'],
    );
    final previous = raw ? j['precio_venta_con_igv'] : j['precio_anterior'];
    final brand = j['marca'] is Map
        ? (j['marca'] as Map)['nombre']
        : j['marca'];
    final stockValue = raw ? j['stock_libre'] : j['stock'];
    final stock = num.tryParse('$stockValue');
    if (stock == null || !stock.isFinite || stock < 0) {
      throw const FormatException('Stock inválido.');
    }
    if (j['nombre'] is! String || (j['nombre'] as String).trim().isEmpty) {
      throw const FormatException('Nombre inválido.');
    }
    if (j['codigo_moneda'] != null && j['codigo_moneda'] != 'PEN') {
      throw const FormatException('Moneda inválida.');
    }
    final images = <String>[];
    final labels = <String, String>{};
    void image(Object? value) {
      final item = value is Map ? value['url'] : value;
      final path = url(item, base);
      if (path != null && !images.contains(path)) images.add(path);
      if (path != null &&
          value is Map &&
          value['texto_alternativo'] is String) {
        labels[path] = value['texto_alternativo'] as String;
      }
    }

    image(raw ? j['imagen_principal'] : j['imagen']);
    if (j['imagenes'] is List) {
      final rows = [...j['imagenes'] as List];
      rows.sort((a, b) {
        if (a is! Map || b is! Map) return 0;
        if ((a['es_principal'] == true) != (b['es_principal'] == true)) {
          return a['es_principal'] == true ? -1 : 1;
        }
        return ((a['orden'] as num?) ?? 0).compareTo((b['orden'] as num?) ?? 0);
      });
      for (final row in rows) {
        image(row);
      }
    }
    final path = <String>[];
    var node = j['subcategoria'];
    final seen = <String>{};
    while (node is Map) {
      final current = id(node['id_categoria']);
      if (!seen.add(current) || seen.length > 20) {
        throw const FormatException('Jerarquía inválida.');
      }
      if (node['activo'] == false) {
        throw const FormatException('Categoría inactiva.');
      }
      final parent = node['id_categoria_padre'];
      if (parent != null && seen.contains(id(parent))) {
        throw const FormatException('Jerarquía inválida.');
      }
      if (parent != null && !path.contains(id(parent))) path.add(id(parent));
      final next = node['categoria'];
      if (next is Map &&
          parent != null &&
          id(next['id_categoria']) != id(parent)) {
        throw const FormatException('Jerarquía inválida.');
      }
      node = next;
    }
    String? discount;
    final d = j['descuento_vigente'];
    if (d is Map && d['es_valido'] != false && d['valor'] != null) {
      discount = d['tipo_descuento'] == 1
          ? '-${d['valor']} %'
          : '-S/ ${(money(d['valor']) / 100).toStringAsFixed(2)}';
    }
    return Product(
      id: id(j['id_producto']),
      slug: j['slug'] as String?,
      name: (j['nombre'] as String).trim(),
      subcategoryId:
          leafId ?? '${j['id_categoria'] ?? j['id_subcategoria'] ?? ''}',
      categoryAncestorIds: List.unmodifiable(ancestors ?? path),
      priceCents: price,
      oldPriceCents: previous != null && money(previous) > price
          ? money(previous)
          : null,
      stock: stock.floor(),
      rating: (j['valoracion_promedio'] as num?)?.toDouble() ?? 0,
      description: j['descripcion'] as String? ?? '',
      art: '',
      brandId: j['id_marca']?.toString(),
      barcode: j['codigo_barras'] as String?,
      serverFavorite: j['favorito'] as bool?,
      discountLabel: discount,
      imageUrls: List.unmodifiable(images),
      imageLabels: Map.unmodifiable(labels),
      features: List.unmodifiable(
        (j['caracteristicas'] as List? ?? []).whereType<String>().take(5),
      ),
      specifications: {
        if (j['especificaciones'] is Map)
          for (final e in (j['especificaciones'] as Map).entries)
            '${e.key}': '${e.value}',
        if (brand is String && brand.isNotEmpty) 'Marca': brand,
        if (j['sku'] is String) 'SKU': j['sku'] as String,
        if (j['garantia_meses'] != null)
          'Garantía': '${j['garantia_meses']} meses',
      },
      isFeatured: j['es_destacado'] == true,
      createdAt: DateTime.tryParse('${j['created_at'] ?? ''}'),
    );
  }
}
