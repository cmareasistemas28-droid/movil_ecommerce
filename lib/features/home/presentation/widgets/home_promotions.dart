import 'package:flutter/material.dart';

import '../../../../shared/widgets/shop_surface.dart';
import '../../../../shared/widgets/reference_circle_button.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/widgets/product_image.dart';
import '../providers/home_catalog.dart';

class HomePromotions extends StatefulWidget {
  const HomePromotions({
    super.key,
    required this.offers,
    required this.newest,
    required this.onProduct,
    required this.onNewest,
  });
  final List<Product> offers;
  final List<Product> newest;
  final ValueChanged<Product> onProduct;
  final VoidCallback onNewest;

  @override
  State<HomePromotions> createState() => _HomePromotionsState();
}

class _HomePromotionsState extends State<HomePromotions> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final slides =
        <
          ({
            String label,
            String title,
            String description,
            String action,
            Product product,
            VoidCallback open,
          })
        >[
          if (widget.offers.isNotEmpty)
            (
              label: 'OFERTAS',
              title:
                  'Ahorra ${HomeCatalog.discountPercent(widget.offers.first)}%',
              description: widget.offers.first.name,
              action: 'Ver oferta',
              product: widget.offers.first,
              open: () => widget.onProduct(widget.offers.first),
            ),
          if (widget.newest.isNotEmpty)
            (
              label: 'NOVEDADES',
              title: 'Descubre tu próximo equipo',
              description: 'Explora lo nuevo en Ciber-Max.',
              action: 'Explorar productos',
              product: widget.newest.first,
              open: widget.onNewest,
            ),
          if (widget.newest.length > 1)
            (
              label: 'PARA TU DÍA A DÍA',
              title: 'Equipa tus mejores ideas',
              description: widget.newest[1].name,
              action: 'Ver producto',
              product: widget.newest[1],
              open: () => widget.onProduct(widget.newest[1]),
            ),
        ];
    if (slides.isEmpty) return const SizedBox.shrink();
    final current = _index % slides.length;
    final slide = slides[current];
    final colors = Theme.of(context).colorScheme;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          slide.label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.primary, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(slide.title, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
          slide.description,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: slide.open, child: Text(slide.action)),
      ],
    );
    return ShopSurface(
      key: const Key('home-promotions'),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final image = SizedBox(
                width: 120,
                child: ProductImage(product: slide.product, height: 120),
              );
              if (constraints.maxWidth < 290 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [text, const SizedBox(height: 12), image],
                );
              }
              return Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 12),
                  image,
                ],
              );
            },
          ),
          if (slides.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                ReferenceCircleButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Promoción anterior',
                  onPressed: () => setState(
                    () =>
                        _index = (current - 1 + slides.length) % slides.length,
                  ),
                ),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    label: 'Promoción ${current + 1} de ${slides.length}',
                    child: ExcludeSemantics(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < slides.length; i++)
                            Container(
                              width: i == current ? 20 : 6,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: i == current
                                    ? colors.primary
                                    : colors.outlineVariant,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                ReferenceCircleButton(
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'Siguiente promoción',
                  onPressed: () =>
                      setState(() => _index = (current + 1) % slides.length),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
