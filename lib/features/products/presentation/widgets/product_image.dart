import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../domain/entities/product.dart';

class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.product,
    this.height = 160,
    this.imageIndex = 0,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });
  final Product product;
  final double height;
  final int imageIndex;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: double.infinity,
    decoration: BoxDecoration(
      color: product.images.isEmpty && product.art.isNotEmpty
          ? ShopColors.mint
          : Theme.of(context).colorScheme.surface,
      borderRadius: borderRadius,
    ),
    child: SourceImage(
      source: product.images.isEmpty
          ? product.primaryImage
          : product.images[imageIndex],
      height: height,
      semanticLabel:
          product.imageLabels[product.images.isEmpty
              ? product.primaryImage
              : product.images[imageIndex]] ??
          'Ilustración de ${product.name}',
    ),
  );
}
