import 'package:flutter/material.dart';

import '../../../app/store/shop_scope.dart';
import '../../../shared/widgets/account_layout.dart';

Future<void> deleteReviewWithConfirmation(
  BuildContext context, {
  required String productId,
  required String productName,
}) async {
  final shop = ShopScope.of(context);
  final remote = shop.customer;
  final session = remote?.sessionVersion;
  if (remote != null && (!remote.authenticated || remote.reviewBusy)) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Eliminar reseña'),
      content: Text('¿Quieres eliminar tu reseña de $productName?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  if (remote != null &&
      (!remote.authenticated ||
          remote.reviewBusy ||
          remote.sessionVersion != session ||
          !identical(shop.customer, remote))) {
    return;
  }
  await accountAction(context, () => shop.deleteReview(productId));
}
