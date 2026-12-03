import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../products/presentation/widgets/product_grid_sliver.dart';
import '../../../products/presentation/widgets/product_load_status.dart';
import '../providers/home_catalog.dart';

class HomeCollectionPage extends StatelessWidget {
  const HomeCollectionPage({super.key, required this.group});
  final HomeProductGroup group;

  @override
  Widget build(BuildContext context) {
    final shop = ShopScope.of(context);
    final products = HomeCatalog(shop).productsFor(group);
    return Scaffold(
      appBar: AppBar(title: Text(group.title)),
      body: SafeArea(
        child: ShopWidth(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ProductLoadStatus(),
                      Text(
                        '${products.length} productos',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ),
              if (products.isEmpty &&
                  (shop.loadingProducts || shop.productsError != null))
                const SliverToBoxAdapter(child: SizedBox.shrink())
              else if (products.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: 'Pronto habrá más productos',
                    message: 'Vuelve a explorar esta selección más adelante.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  sliver: ProductGridSliver(products: products),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
