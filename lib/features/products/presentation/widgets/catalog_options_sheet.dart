import 'package:flutter/material.dart';

import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../domain/catalog_models.dart';
import '../providers/storefront_controller.dart';

class CatalogOptionsSheet extends StatefulWidget {
  const CatalogOptionsSheet({
    super.key,
    required this.query,
    required this.store,
  });
  final ProductQuery query;
  final StorefrontController store;
  @override
  State<CatalogOptionsSheet> createState() => _CatalogOptionsSheetState();
}

class _CatalogOptionsSheetState extends State<CatalogOptionsSheet> {
  final _form = GlobalKey<FormState>();
  late final _brands = widget.query.brands.toSet();
  late final _minimum = TextEditingController(
    text: _price(widget.query.minPriceCents),
  );
  late final _maximum = TextEditingController(
    text: _price(widget.query.maxPriceCents),
  );
  late final _discount = TextEditingController(
    text: widget.query.minDiscount == 0 ? '' : '${widget.query.minDiscount}',
  );
  late final _barcode = TextEditingController(text: widget.query.barcode);
  late bool _stock = widget.query.inStock, _featured = widget.query.featured;
  late String _order = widget.query.order;
  String _price(int? cents) =>
      cents == null ? '' : (cents / 100).toStringAsFixed(2);
  int? _cents(String value) => value.trim().isEmpty
      ? null
      : (double.parse(value.replaceAll(',', '.')) * 100).round();
  String? _validatePrice(String? value) =>
      value == null ||
          value.trim().isEmpty ||
          RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(value.trim())
      ? null
      : 'Ingresa un precio válido.';
  void _apply() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      ProductQuery(
        categoryId: widget.query.categoryId,
        search: widget.query.search,
        brands: _brands.toList()..sort(),
        barcode: _barcode.text.trim(),
        inStock: _stock,
        featured: _featured,
        minDiscount: int.tryParse(_discount.text) ?? 0,
        minPriceCents: _cents(_minimum.text),
        maxPriceCents: _cents(_maximum.text),
        order: _order,
      ),
    );
  }

  void _clear() => setState(() {
    _brands.clear();
    _minimum.clear();
    _maximum.clear();
    _discount.clear();
    _barcode.clear();
    _stock = _featured = false;
    _order = '';
  });
  @override
  void dispose() {
    _minimum.dispose();
    _maximum.dispose();
    _discount.dispose();
    _barcode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Filtrar productos',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey(_order),
                initialValue: _order,
                decoration: accountInput(context, 'Ordenar por'),
                items: const [
                  DropdownMenuItem(
                    value: '',
                    child: Text(
                      'Más recientes / relevancia',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'precio_asc',
                    child: Text('Menor precio'),
                  ),
                  DropdownMenuItem(
                    value: 'precio_desc',
                    child: Text('Mayor precio'),
                  ),
                  DropdownMenuItem(value: 'nombre', child: Text('Nombre')),
                  DropdownMenuItem(
                    value: 'descuento',
                    child: Text('Mayor descuento'),
                  ),
                ],
                onChanged: (v) => setState(() => _order = v ?? ''),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('filter-min-price'),
                      controller: _minimum,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: accountInput(context, 'Desde S/'),
                      validator: _validatePrice,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('filter-max-price'),
                      controller: _maximum,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: accountInput(context, 'Hasta S/'),
                      validator: (v) {
                        final e = _validatePrice(v);
                        if (e != null) return e;
                        if (_validatePrice(_minimum.text) == null &&
                            _cents(_minimum.text) != null &&
                            _cents(v ?? '') != null &&
                            _cents(v!)! < _cents(_minimum.text)!) {
                          return 'Debe ser mayor al mínimo.';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('filter-discount'),
                controller: _discount,
                keyboardType: TextInputType.number,
                decoration: accountInput(context, 'Descuento mínimo (%)'),
                validator: (v) =>
                    (v ?? '').isEmpty ||
                        (int.tryParse(v!) != null &&
                            int.parse(v) >= 0 &&
                            int.parse(v) <= 90)
                    ? null
                    : 'Usa un porcentaje de 0 a 90.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('filter-barcode'),
                controller: _barcode,
                maxLength: 50,
                decoration: accountInput(context, 'Código de barras o SKU')
                    .copyWith(
                      prefixIcon: const Icon(Icons.qr_code_scanner_rounded),
                    ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Solo con stock'),
                value: _stock,
                onChanged: (v) => setState(() => _stock = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Solo destacados'),
                value: _featured,
                onChanged: (v) => setState(() => _featured = v ?? false),
              ),
              const SizedBox(height: 8),
              Text('Marcas', style: Theme.of(context).textTheme.titleMedium),
              ListenableBuilder(
                listenable: widget.store,
                builder: (context, _) => Column(
                  children: [
                    if (widget.store.loadingBrands)
                      const LinearProgressIndicator(),
                    if (widget.store.brandsError != null) ...[
                      Text(widget.store.brandsError!.message),
                      TextButton(
                        onPressed: widget.store.refreshBrands,
                        child: const Text('Reintentar marcas'),
                      ),
                    ],
                    for (final brand in widget.store.brands)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: brand.logo == null
                            ? null
                            : SourceImage(
                                source: brand.logo,
                                width: 28,
                                height: 28,
                                excludeFromSemantics: true,
                              ),
                        title: Text(brand.name),
                        subtitle: Text('${brand.count} productos'),
                        value: _brands.contains(brand.id),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _brands.add(brand.id);
                          } else {
                            _brands.remove(brand.id);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('apply-product-filters'),
                onPressed: _apply,
                child: const Text('Aplicar filtros'),
              ),
              TextButton(
                onPressed: _clear,
                child: const Text('Limpiar filtros'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
