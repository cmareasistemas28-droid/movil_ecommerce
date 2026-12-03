import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';

class ProductLoadStatus extends StatelessWidget {
  const ProductLoadStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    if (shop.loadingProducts) {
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
            Expanded(child: Text('Cargando productos…')),
          ],
        ),
      );
    }
    if (shop.productsError != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shop.productsError!, key: const Key('products-error')),
            TextButton.icon(
              key: const Key('products-retry'),
              onPressed: shop.refreshProducts,
              icon: const Icon(Icons.refresh, size: 20),
              label: const Text('Reintentar productos'),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
