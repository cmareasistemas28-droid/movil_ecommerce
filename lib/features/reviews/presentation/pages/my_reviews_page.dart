import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/browse_products_button.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../../customer/presentation/customer_controller.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/widgets/rating_star.dart';
import '../../domain/entities/customer_review.dart';
import '../review_actions.dart';
import 'review_form_page.dart';

class MyReviewsPage extends StatefulWidget {
  const MyReviewsPage({super.key, this.onExplore});
  final VoidCallback? onExplore;

  @override
  State<MyReviewsPage> createState() => _MyReviewsPageState();
}

class _MyReviewsPageState extends State<MyReviewsPage> {
  CustomerController? _remote;
  int? _session;
  bool _pendingLoad = false;
  String? _openingProduct;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final remote = ShopScope.of(context).customer;
    if (identical(remote, _remote)) return;
    _remote?.removeListener(_onRemoteChanged);
    _remote = remote;
    _openingProduct = null;
    _session = remote?.sessionVersion;
    remote?.addListener(_onRemoteChanged);
    _queueRefresh();
  }

  void _onRemoteChanged() {
    if (!mounted) return;
    if (_session != _remote?.sessionVersion) {
      _session = _remote?.sessionVersion;
      _openingProduct = null;
      _queueRefresh();
    }
    setState(() {});
  }

  void _queueRefresh() {
    final remote = _remote;
    final session = _session;
    _pendingLoad = remote?.authenticated == true;
    if (!_pendingLoad) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !identical(remote, _remote) || session != _session) {
        return;
      }
      await remote!.refreshReviews();
      if (mounted && identical(remote, _remote) && session == _session) {
        setState(() => _pendingLoad = false);
      }
    });
  }

  @override
  void dispose() {
    _remote?.removeListener(_onRemoteChanged);
    super.dispose();
  }

  Future<void> _openProduct(
    CustomerReview review, {
    bool editing = false,
  }) async {
    if (!review.productActive || _openingProduct != null) return;
    final shop = ShopScope.of(context);
    final remote = _remote;
    final session = _session;
    setState(() => _openingProduct = review.productId);
    Product? product;
    final loaded = await accountAction(context, () async {
      product = remote == null
          ? shop.products
                .where((item) => item.id == review.productId)
                .firstOrNull
          : await remote.productForReview(review);
    });
    if (!mounted || !identical(remote, _remote) || session != _session) return;
    setState(() => _openingProduct = null);
    if (!loaded || product == null) return;
    if (editing) {
      await openShopPage<void>(context, ReviewFormPage(product: product!));
    } else {
      await Navigator.pushNamed(context, '/product', arguments: product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final remote = _remote;
    final private = remote == null || remote.authenticated;
    final loading = _pendingLoad || (remote?.loadingReviews ?? false);
    final reviews = private
        ? (remote?.reviews ?? shop.reviews)
        : <CustomerReview>[];
    final busy = _openingProduct != null || (remote?.reviewBusy ?? false);
    return AccountPage(
      title: 'Mis reseñas',
      actions: [
        if (remote != null && private)
          IconButton(
            tooltip: 'Actualizar reseñas',
            onPressed: loading || remote.loadingMoreReviews || busy
                ? null
                : remote.refreshReviews,
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
      children: [
        BrowseProductsButton(onPressed: widget.onExplore),
        const SizedBox(height: 16),
        if (remote != null)
          CustomerStatus(
            controller: remote,
            loading: private && loading,
            error: private ? remote.reviewsError : null,
            onRetry: () => remote.reviews.isNotEmpty && remote.reviewsHasMore
                ? remote.loadMoreReviews()
                : remote.refreshReviews(),
          ),
        if (private &&
            !loading &&
            remote?.reviewsError == null &&
            reviews.isEmpty)
          const EmptyState(
            icon: Icons.rate_review_outlined,
            title: 'Todavía no escribiste reseñas',
            message:
                'Abre un producto y comparte tu experiencia para verla aquí.',
          ),
        if (private && !loading)
          for (final review in reviews)
            AccountCard(
              key: ValueKey('my-review-${review.id ?? review.productId}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (review.productImage != null) ...[
                        SourceImage(
                          source: review.productImage,
                          width: 56,
                          height: 56,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          review.productName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  if (!review.productActive) ...[
                    const SizedBox(height: 8),
                    const Text('Producto no disponible'),
                  ],
                  const SizedBox(height: 8),
                  Semantics(
                    label: '${review.rating} de 5 estrellas',
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          for (var index = 0; index < 5; index++)
                            RatingStar(fill: index < review.rating ? 1 : 0),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(review.comment),
                  const SizedBox(height: 8),
                  Text(
                    review.updatedAt == null
                        ? accountPeruDate(context, review.createdAt)
                        : 'Actualizada el ${accountPeruDate(context, review.updatedAt!)}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_openingProduct == review.productId) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(
                      semanticsLabel: 'Abriendo producto',
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (review.productActive &&
                          (remote != null ||
                              shop.products.any(
                                (p) => p.id == review.productId,
                              ))) ...[
                        TextButton(
                          onPressed: busy ? null : () => _openProduct(review),
                          child: const Text('Ver producto'),
                        ),
                        IconButton(
                          tooltip: 'Editar reseña de ${review.productName}',
                          onPressed: busy
                              ? null
                              : () => _openProduct(review, editing: true),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                      IconButton(
                        tooltip: 'Eliminar reseña de ${review.productName}',
                        onPressed: busy
                            ? null
                            : () => deleteReviewWithConfirmation(
                                context,
                                productId: review.productId,
                                productName: review.productName,
                              ),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        if (remote != null && private && !loading && remote.reviewsHasMore)
          OutlinedButton(
            onPressed: remote.loadingMoreReviews || busy
                ? null
                : remote.loadMoreReviews,
            child: Text(remote.loadingMoreReviews ? 'Cargando…' : 'Cargar más'),
          ),
      ],
    );
  }
}
