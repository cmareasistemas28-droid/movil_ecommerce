import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../../shared/widgets/browse_products_button.dart';
import '../../../products/presentation/widgets/product_grid_sliver.dart';

class ApiFavoritesPage extends StatefulWidget {
  const ApiFavoritesPage({super.key, this.onExplore});
  final VoidCallback? onExplore;
  @override
  State<ApiFavoritesPage> createState() => _ApiFavoritesPageState();
}

class _ApiFavoritesPageState extends State<ApiFavoritesPage> {
  int? _session;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = ShopScope.of(context).customer!;
    if (_session != controller.sessionVersion) {
      _session = controller.sessionVersion;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.refreshFavorites();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ShopScope.of(context).customer!;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis favoritos')),
      body: SafeArea(
        child: ShopWidth(
          child: RefreshIndicator(
            onRefresh: controller.refreshFavorites,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BrowseProductsButton(onPressed: widget.onExplore),
                        const SizedBox(height: 16),
                        CustomerStatus(
                          controller: controller,
                          loading: controller.loadingFavorites,
                          error: controller.favoritesError,
                          onRetry: controller.refreshFavorites,
                        ),
                        if (controller.authenticated)
                          Text(
                            '${controller.favoriteCount} ${controller.favoriteCount == 1 ? 'favorito' : 'favoritos'}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                      ],
                    ),
                  ),
                ),
                if (controller.authenticated &&
                    !controller.loadingFavorites &&
                    controller.favoriteProducts.isEmpty &&
                    controller.favoritesError == null)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: Icons.bookmark_border_rounded,
                      title: 'Guarda lo que te gusta',
                      message: 'Toca el ícono de guardar de un producto para añadirlo aquí.',
                    ),
                  ),
                if (controller.authenticated)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    sliver: ProductGridSliver(
                      products: controller.favoriteProducts,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
