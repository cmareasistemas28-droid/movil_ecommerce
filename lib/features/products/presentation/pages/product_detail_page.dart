import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:async';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/extensions/money.dart';
import '../../../../shared/widgets/reference_circle_button.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/shop_surface.dart';
import '../../domain/entities/product.dart';
import '../widgets/cart_added_message.dart';
import '../widgets/favorite_button.dart';
import '../widgets/product_gallery.dart';
import '../widgets/product_purchase_bar.dart';
import '../widgets/product_reviews.dart';
import '../widgets/rating_star.dart';
import '../widgets/product_card.dart';
import 'catalog_page.dart';
import '../../../customer/presentation/customer_controller.dart';

class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({super.key, required this.product});
  final Product product;
  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  int _quantity = 1;
  final _cartMessage = CartAddedMessageController();
  CustomerController? _customer;
  int? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final customer = ShopScope.of(context).customer;
    if (identical(customer, _customer) &&
        customer?.sessionVersion == _session) {
      return;
    }
    _customer = customer;
    _session = customer?.sessionVersion;
    if (customer != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(customer, _customer)) {
          customer.loadProductReviews(widget.product);
        }
      });
    }
  }

  @override
  void dispose() {
    _cartMessage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final product =
        shop.customer?.detailedProduct(widget.product.id) ?? widget.product;
    final state = shop.customer?.reviewState(product.id);
    final metadata = shop.customer?.productDetails(product.id);
    final unavailable = state?.error?.statusCode == 404;
    final available = unavailable
        ? 0
        : shop.availableStock(product) - shop.quantityOf(product.id);
    final selected = available > 0 ? _quantity.clamp(1, available) : 0;
    final theme = Theme.of(context);
    final serverSummary = shop.customer?.reviewState(product.id).summary;
    final rating = serverSummary != null
        ? (serverSummary.count > 0 ? serverSummary.average : null)
        : product.rating > 0
        ? product.rating
        : shop.reviewFor(product.id)?.rating.toDouble();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: theme.colorScheme.surface,
        systemNavigationBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        body: SafeArea(
          top: false,
          bottom: false,
          child: ShopWidth(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.depth == 0 &&
                    notification.metrics.extentAfter < 280 &&
                    shop.customer != null) {
                  unawaited(shop.customer!.loadMoreProductReviews(product));
                }
                return false;
              },
              child: ListView(
                key: const Key('detail-scroll'),
                padding: EdgeInsets.zero,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) => ProductGallery(
                      product: product,
                      height:
                          (constraints.maxWidth * .63).clamp(200.0, 340.0) +
                          MediaQuery.paddingOf(context).top,
                      information: ShopSurface(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              product.name,
                              style: theme.textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (rating != null) ...[
                                  const RatingStar(size: 15),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  rating == null ? 'Sin reseñas' : '$rating',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (product.oldPriceCents != null)
                                  Text(
                                    soles(product.oldPriceCents!),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.primary,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                Text(
                                  soles(product.priceCents),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      overlay: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: BackButton(
                              color: theme.colorScheme.onSurface,
                              style: ReferenceCircleButton.styleOf(context),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                          FavoriteButton(product: product),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (state?.loading == true)
                          const LinearProgressIndicator(),
                        if (state?.error != null)
                          AccountCard(
                            child: Column(
                              children: [
                                Text(state!.error!.message),
                                TextButton.icon(
                                  onPressed: () =>
                                      shop.customer!.loadProductReviews(
                                        widget.product,
                                        refresh: true,
                                      ),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Reintentar'),
                                ),
                              ],
                            ),
                          ),
                        if (metadata?.trail.isNotEmpty == true)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Wrap(
                              spacing: 4,
                              children: [
                                for (
                                  var index = 0;
                                  index < metadata!.trail.length;
                                  index++
                                )
                                  TextButton(
                                    onPressed: () => openShopPage<void>(
                                      context,
                                      CatalogPage(
                                        categoryId: metadata.trail.first.id,
                                        subcategoryId: index >= 1
                                            ? metadata.trail[1].id
                                            : null,
                                        subclassId: index >= 2
                                            ? metadata.trail[2].id
                                            : null,
                                      ),
                                    ),
                                    child: Text(
                                      '${metadata.trail[index].name}${index < metadata.trail.length - 1 ? ' ›' : ''}',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        Text(
                          available <= 0
                              ? 'Sin stock'
                              : 'Stock disponible: ${product.stock}',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        if (product.features.isNotEmpty)
                          AccountCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Características',
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 8),
                                for (final feature in product.features)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Text('• $feature'),
                                  ),
                              ],
                            ),
                          ),
                        AccountCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Descripción',
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                product.description,
                                style: theme.textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                        AccountCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Especificaciones',
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              for (final spec
                                  in product.specifications.entries) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    alignment: WrapAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        spec.key,
                                        style: TextStyle(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                      Text(
                                        spec.value,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),
                              ],
                            ],
                          ),
                        ),
                        AccountCard(child: ProductReviews(product: product)),
                        if (metadata?.related.isNotEmpty == true) ...[
                          Text(
                            'Productos relacionados',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) => Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final item in metadata!.related)
                                  SizedBox(
                                    width: constraints.maxWidth < 300
                                        ? constraints.maxWidth
                                        : (constraints.maxWidth - 12) / 2,
                                    child: ProductCard(
                                      product: item,
                                      compact: true,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: ProductPurchaseBar(
          unavailableLabel: unavailable
              ? 'Producto no disponible'
              : product.stock <= 0
              ? 'Sin stock'
              : null,
          messageController: _cartMessage,
          quantity: selected,
          available: available,
          unitPriceCents: product.priceCents,
          onQuantityChanged: (value) => setState(() => _quantity = value),
          onAdd: available <= 0
              ? null
              : () {
                  shop.add(product, selected);
                  setState(() => _quantity = 1);
                  _cartMessage.show();
                },
        ),
      ),
    );
  }
}
