import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/extensions/money.dart';
import '../../domain/entities/product.dart';
import 'cart_added_message.dart';
import 'favorite_button.dart';
import 'product_image.dart';
import 'rating_star.dart';
import '../../../../shared/widgets/shop_surface.dart';

class ProductCard extends StatefulWidget {
  const ProductCard({super.key, required this.product, this.compact = false});
  final Product product;
  final bool compact;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  final _cartMessage = CartAddedMessageController();

  @override
  void dispose() {
    _cartMessage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final compact =
        widget.compact && MediaQuery.textScalerOf(context).scale(14) <= 19;
    final shop = ShopScope.of(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final rating = product.rating > 0
        ? product.rating
        : shop.reviewFor(product.id)?.rating.toDouble();
    final full =
        shop.checkoutInProgress ||
        shop.quantityOf(product.id) >= shop.availableStock(product);
    void open() => Navigator.pushNamed(context, '/product', arguments: product);
    return ShopSurface(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: open,
                  child: ProductImage(
                    product: product,
                    height: compact ? 64 : 112,
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: FavoriteButton(product: product),
              ),
              if (product.oldPriceCents != null &&
                  product.oldPriceCents! > product.priceCents)
                Positioned(
                  top: 0,
                  left: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        product.discountLabel ??
                            '-${((product.oldPriceCents! - product.priceCents) * 100 / product.oldPriceCents!).floor()} %',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: open,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: compact ? 51 : 54),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        product.name,
                        maxLines: compact ? 3 : null,
                        overflow: compact ? TextOverflow.ellipsis : null,
                        style: compact
                            ? Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontSize: 13, height: 1.3)
                            : Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                ),
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (rating != null) const RatingStar(size: 16),
                    Text(
                      rating == null ? 'Sin reseñas' : '$rating',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (product.oldPriceCents != null)
                            Text(
                              soles(product.oldPriceCents!),
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).colorScheme.primary,
                                decoration: TextDecoration.lineThrough,
                              ),
                            )
                          else
                            const SizedBox(height: 15),
                          Text(
                            soles(product.priceCents),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: full
                          ? 'Stock máximo en el carrito'
                          : 'Agregar ${product.name}',
                      onPressed: full
                          ? null
                          : () {
                              shop.add(product);
                              _cartMessage.show();
                            },
                      icon: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: full
                              ? Theme.of(context).colorScheme.onSurface
                                    .withValues(alpha: .15)
                              : Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.add,
                          size: 16,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                CartAddedMessage(
                  controller: _cartMessage,
                  maxLines: compact ? 1 : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
