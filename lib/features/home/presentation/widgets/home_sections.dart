import 'package:flutter/material.dart';

import '../../../../shared/widgets/shop_surface.dart';
import '../../../categories/domain/entities/product_category.dart';
import '../../../categories/presentation/widgets/category_browse_tile.dart';

class HomeSectionHeading extends StatelessWidget {
  const HomeSectionHeading({
    super.key,
    required this.title,
    required this.onViewAll,
    required this.actionKey,
    this.actionLabel = 'Ver todos',
  });
  final String title;
  final VoidCallback onViewAll;
  final Key actionKey;
  final String actionLabel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final heading = Text(
          title,
          style: Theme.of(context).textTheme.titleLarge,
        );
        final action = TextButton(
          key: actionKey,
          onPressed: onViewAll,
          child: Text(actionLabel),
        );
        if (constraints.maxWidth < 290 ||
            MediaQuery.textScalerOf(context).scale(14) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [heading, action],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            const SizedBox(width: 8),
            action,
          ],
        );
      },
    ),
  );
}

class HomeCategories extends StatelessWidget {
  const HomeCategories({
    super.key,
    required this.categories,
    required this.onSelected,
  });
  final List<ProductCategory> categories;
  final ValueChanged<ProductCategory> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const Key('home-categories'),
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final category in categories)
          Padding(
            padding: const EdgeInsets.only(right: 12, bottom: 8),
            child: SizedBox(
              width: MediaQuery.textScalerOf(context).scale(14) > 20
                  ? 156
                  : 108,
              child: ShopSurface(
                padding: EdgeInsets.zero,
                child: InkWell(
                  key: ValueKey('home-category-${category.id}'),
                  onTap: () => onSelected(category),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 16,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          catalogIconFor(category.slug ?? category.id),
                          color: Theme.of(context).colorScheme.primary,
                          size: 24,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          category.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class HomeBenefits extends StatelessWidget {
  const HomeBenefits({super.key});

  @override
  Widget build(BuildContext context) => ShopSurface(
    key: const Key('home-benefits'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Beneficios de comprar',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final benefit in const [
          (
            Icons.local_shipping_outlined,
            'Delivery',
            'Elige tu dirección de entrega antes de comprar.',
          ),
          (
            Icons.lock_outline_rounded,
            'Pagos seguros',
            'Revisa el detalle y el total antes de confirmar.',
          ),
          (
            Icons.verified_user_outlined,
            'Garantía',
            'Consulta la cobertura de garantía de tu producto.',
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    benefit.$1,
                    size: 22,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        benefit.$2,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        benefit.$3,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
