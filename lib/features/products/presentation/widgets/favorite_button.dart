import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/reference_circle_button.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../domain/entities/product.dart';

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.product, this.size = 44});
  final Product product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final selected = shop.isFavorite(product.id);
    return IconButton(
      isSelected: selected,
      tooltip:
          '${selected ? 'Quitar de' : 'Agregar a'} favoritos: ${product.name}',
      onPressed: shop.customer?.favoriteBusy(product.id) == true
          ? null
          : () async {
              if (shop.customer != null && !shop.customer!.authenticated) {
                await openShopPage<bool>(context, const LoginPage());
                return;
              }
              if (shop.customer == null) {
                await shop.toggleFavorite(product.id);
              } else {
                await accountAction(
                  context,
                  () =>
                      shop.toggleFavorite(product.id, selectedProduct: product),
                );
              }
            },
      icon: Icon(
        Icons.bookmark_border_rounded,
        size: 19,
        color: Theme.of(context).colorScheme.primary,
      ),
      selectedIcon: Icon(
        Icons.bookmark_rounded,
        color: Theme.of(context).colorScheme.primary,
        size: 19,
      ),
      style: ReferenceCircleButton.styleOf(context, size: size),
    );
  }
}
