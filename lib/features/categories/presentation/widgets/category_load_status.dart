import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';

class CategoryLoadStatus extends StatelessWidget {
  const CategoryLoadStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    if (shop.loadingCategories) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Cargando categorías…')),
          ],
        ),
      );
    }
    if (shop.categoriesError != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shop.categoriesError!, key: const Key('categories-error')),
            TextButton.icon(
              key: const Key('categories-retry'),
              onPressed: shop.refreshCategories,
              icon: const Icon(Icons.refresh, size: 20),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    if (shop.usesRemoteCategories && shop.categories.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: Text('Aún no hay categorías disponibles.'),
      );
    }
    return const SizedBox.shrink();
  }
}
