import 'package:flutter/material.dart';

import '../../../../shared/widgets/shop_surface.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../../../shared/extensions/money.dart';
import '../../domain/catalog_models.dart';
import '../../domain/entities/product.dart';

class CatalogSuggestions extends StatelessWidget {
  const CatalogSuggestions({
    super.key,
    required this.data,
    required this.onProduct,
    required this.onSearch,
    required this.onCategory,
  });
  final SearchSuggestions data;
  final ValueChanged<Product> onProduct;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onCategory;
  @override
  Widget build(BuildContext context) {
    if (data.products.isEmpty &&
        data.brands.isEmpty &&
        data.categories.isEmpty &&
        data.related.isEmpty &&
        data.popular.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ShopSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Sugerencias', style: Theme.of(context).textTheme.titleMedium),
            for (final p in data.products.take(4))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SourceImage(
                  source: p.primaryImage,
                  width: 36,
                  height: 36,
                  excludeFromSemantics: true,
                ),
                title: Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(soles(p.priceCents)),
                onTap: () => onProduct(p),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final text in {
                  ...data.brands,
                  ...data.related,
                  ...data.popular,
                }.take(6))
                  ActionChip(
                    label: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => onSearch(text),
                  ),
                for (final category in data.categories.take(4))
                  ActionChip(
                    label: Text(category.name),
                    onPressed: () => onCategory(category.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
