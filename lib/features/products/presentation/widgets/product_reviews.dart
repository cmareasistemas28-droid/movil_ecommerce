import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../customer/domain/customer_models.dart';
import '../../../customer/presentation/customer_controller.dart';
import '../../../reviews/domain/entities/customer_review.dart';
import '../../../reviews/presentation/pages/review_form_page.dart';
import '../../../reviews/presentation/review_actions.dart';
import '../../domain/entities/product.dart';
import 'rating_star.dart';

class ProductReviews extends StatefulWidget {
  const ProductReviews({super.key, required this.product});
  final Product product;

  @override
  State<ProductReviews> createState() => _ProductReviewsState();
}

class _ProductReviewsState extends State<ProductReviews> {
  CustomerController? _remote;
  int? _session;
  int _request = 0;
  bool _pendingLoad = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final remote = ShopScope.of(context).customer;
    if (identical(remote, _remote)) return;
    _remote?.removeListener(_onRemoteChanged);
    _remote = remote;
    _session = remote?.sessionVersion;
    remote?.addListener(_onRemoteChanged);
    _queueLoad(refresh: false);
  }

  @override
  void didUpdateWidget(covariant ProductReviews oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.id != widget.product.id ||
        oldWidget.product.slug != widget.product.slug) {
      _queueLoad();
    }
  }

  void _onRemoteChanged() {
    if (!mounted) return;
    if (_session != _remote?.sessionVersion) {
      _session = _remote?.sessionVersion;
      _queueLoad(refresh: true);
    }
    setState(() {});
  }

  void _queueLoad({bool refresh = true}) {
    final remote = _remote;
    final product = widget.product;
    final request = ++_request;
    _pendingLoad = remote != null;
    if (remote == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || request != _request) return;
      await remote.loadProductReviews(product, refresh: refresh);
      if (mounted && request == _request) {
        setState(() => _pendingLoad = false);
      }
    });
  }

  Future<void> _edit() async {
    final remote = _remote;
    final session = _session;
    await openShopPage<void>(context, ReviewFormPage(product: widget.product));
    if (mounted &&
        remote != null &&
        identical(remote, _remote) &&
        session == _session) {
      setState(() => _queueLoad(refresh: true));
    }
  }

  @override
  void dispose() {
    _remote?.removeListener(_onRemoteChanged);
    super.dispose();
  }

  Widget _stars(double rating) => Semantics(
    label: '${rating.toStringAsFixed(1)} de 5 estrellas',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < 5; index++)
            RatingStar(fill: (rating - index).clamp(0, 1).toDouble()),
        ],
      ),
    ),
  );

  Widget _reviewCard(
    CustomerReview review, {
    bool mine = false,
    bool actions = false,
  }) {
    final theme = Theme.of(context);
    final busy = _remote?.reviewBusy ?? false;
    return AccountCard(
      key: ValueKey(
        '${mine ? 'own' : 'public'}-review-${review.id ?? review.productId}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            mine
                ? 'Tu reseña'
                : (review.author?.trim().isNotEmpty == true
                      ? review.author!
                      : 'Cliente'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _stars(review.rating.toDouble()),
          ),
          const SizedBox(height: 12),
          Text(review.comment, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text(
            review.updatedAt == null
                ? accountPeruDate(context, review.createdAt)
                : 'Actualizada el ${accountPeruDate(context, review.updatedAt!)}',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (actions) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (review.productActive)
                  TextButton.icon(
                    onPressed: busy ? null : _edit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar mi reseña'),
                  ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => deleteReviewWithConfirmation(
                          context,
                          productId: widget.product.id,
                          productName: widget.product.name,
                        ),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Eliminar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _summary(ReviewSummary summary) {
    if (summary.count <= 0) {
      return const AccountCard(child: Text('Sin reseñas'));
    }
    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                summary.average.toStringAsFixed(1).replaceAll('.', ','),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              _stars(summary.average),
              Text(
                '${summary.count} ${summary.count == 1 ? 'reseña' : 'reseñas'}',
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var stars = 5; stars >= 1; stars--)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Semantics(
                label:
                    '$stars estrellas: ${summary.distribution[stars] ?? 0} reseñas',
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Text('$stars'),
                      const SizedBox(width: 4),
                      const RatingStar(size: 16),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: summary.count <= 0
                              ? 0
                              : ((summary.distribution[stars] ?? 0) /
                                        summary.count)
                                    .clamp(0, 1)
                                    .toDouble(),
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('${summary.distribution[stars] ?? 0}'),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _participation(ReviewSummary summary) {
    final remote = _remote!;
    switch (summary.state) {
      case 'invitado':
        return [
          const Text('Inicia sesión para opinar.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => openShopPage<void>(context, const LoginPage()),
            icon: const Icon(Icons.login_rounded),
            label: const Text('Iniciar sesión'),
          ),
        ];
      case 'sin_compra':
        return [
          const Text('Podrás opinar cuando compres y recibas este producto.'),
        ];
      case 'puede':
        return [
          if (remote.authenticated)
            OutlinedButton.icon(
              onPressed: remote.reviewBusy ? null : _edit,
              icon: const Icon(Icons.rate_review_outlined),
              label: const Text('Escribir reseña'),
            ),
        ];
      case 'publicada':
        final mine = summary.mine;
        return [
          if (remote.authenticated && mine != null)
            _reviewCard(mine, mine: true, actions: true),
        ];
      case 'retirada':
        return [
          if (remote.authenticated)
            const AccountCard(
              child: Text('Tu reseña fue retirada por moderación.'),
            ),
        ];
      default:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remote = _remote;
    if (remote == null) {
      final review = ShopScope.of(context).reviewFor(widget.product.id);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Reseñas', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          const Text('Comparte tu experiencia con este producto.'),
          const SizedBox(height: 16),
          if (review != null)
            _reviewCard(review, mine: true)
          else
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text('Aún no has escrito una reseña de este producto.'),
            ),
          OutlinedButton.icon(
            onPressed: _edit,
            icon: const Icon(Icons.rate_review_outlined),
            label: Text(
              review == null ? 'Escribir reseña' : 'Editar mi reseña',
            ),
          ),
        ],
      );
    }
    final state = remote.reviewState(widget.product.id);
    final loading = _pendingLoad || state.loading;
    final summary = state.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Reseñas', style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        if (remote.authenticated)
          CustomerStatus(
            controller: remote,
            loading: loading,
            error: state.error,
            onRetry: () => state.reviews.isNotEmpty && !loading && state.hasMore
                ? remote.loadMoreProductReviews(widget.product)
                : remote.loadProductReviews(widget.product, refresh: true),
          )
        else if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: LinearProgressIndicator(semanticsLabel: 'Cargando reseñas'),
          )
        else if (state.error != null)
          AccountCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(state.error!.message),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () =>
                      remote.loadProductReviews(widget.product, refresh: true),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        if (!loading && summary != null) ...[
          _summary(summary),
          if (state.error == null) ..._participation(summary),
          const SizedBox(height: 16),
        ],
        if (!loading) ...[
          if (state.reviews.isEmpty && state.error == null)
            const Text('Todavía no hay reseñas publicadas.'),
          for (final review in state.reviews) _reviewCard(review),
          if (state.hasMore)
            OutlinedButton(
              onPressed: state.loadingMore
                  ? null
                  : () => remote.loadMoreProductReviews(widget.product),
              child: Text(state.loadingMore ? 'Cargando…' : 'Cargar más'),
            ),
        ],
      ],
    );
  }
}
