import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/shop_surface.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../../products/domain/catalog_models.dart';
import '../../../products/presentation/pages/catalog_page.dart';

class StoreHomeBanners extends StatelessWidget {
  const StoreHomeBanners({super.key});

  Future<void> _open(BuildContext context, StoreBanner banner) async {
    final link = banner.link;
    if (link == null || link.isEmpty) return;
    final base = Uri.parse('https://ecomers-ciber-max-laravel.onrender.com/');
    final uri = base.resolve(link);
    if (!['https', 'http'].contains(uri.scheme) || uri.userInfo.isNotEmpty) {
      return;
    }
    final shop = ShopScope.of(context);
    if (uri.origin == base.origin) {
      final product = shop.products
          .where((p) => p.slug != null && uri.pathSegments.lastOrNull == p.slug)
          .firstOrNull;
      if (product != null) {
        Navigator.pushNamed(context, '/product', arguments: product);
        return;
      }
      if (uri.pathSegments.lastOrNull == 'productos' ||
          uri.pathSegments.lastOrNull == 'tienda') {
        final q = uri.queryParameters;
        int? cents(String key) => double.tryParse(q[key] ?? '') == null
            ? null
            : (double.parse(q[key]!) * 100).round();
        await openShopPage<void>(
          context,
          CatalogPage(
            initialFilters: ProductQuery(
              search: q['buscar'] ?? '',
              categoryId: q['id_categoria'] ?? q['id_subcategoria'],
              brands:
                  uri.queryParametersAll['id_marca[]'] ??
                  (q['id_marca'] == null ? const [] : [q['id_marca']!]),
              featured: q['destacados'] == '1',
              inStock: q['con_stock'] == '1',
              minDiscount:
                  int.tryParse(q['descuento_min'] ?? '')?.clamp(0, 90) ?? 0,
              minPriceCents: cents('precio_min'),
              maxPriceCents: cents('precio_max'),
              order: q['orden'] ?? '',
            ),
          ),
        );
        return;
      }
    }
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      /* Keep the storefront usable if no browser is installed. */
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la promoción.')),
      );
    }
  }

  Widget _banner(BuildContext context, StoreBanner banner) => ShopSurface(
    padding: EdgeInsets.zero,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: banner.link?.isNotEmpty == true
            ? () => _open(context, banner)
            : null,
        child: AspectRatio(
          aspectRatio: 2.7,
          child: SourceImage(
            source: banner.image,
            fit: BoxFit.cover,
            semanticLabel: banner.title,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final home = ShopScope.of(context).storefront?.home;
    if (home == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final banner in home.banners)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _banner(context, banner),
          ),
        for (final section in home.sections.where(
          (s) => s.banners.isNotEmpty,
        )) ...[
          if (section.title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                section.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 500
                  ? 1
                  : section.columns.clamp(1, 3);
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final banner in section.banners)
                    SizedBox(
                      width:
                          (constraints.maxWidth - 12 * (columns - 1)) / columns,
                      child: _banner(context, banner),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}
