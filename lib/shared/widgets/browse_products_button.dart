import 'package:flutter/material.dart';

class BrowseProductsButton extends StatelessWidget {
  const BrowseProductsButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed:
        onPressed ??
        () => Navigator.of(context).pushReplacementNamed('/products'),
    icon: const Icon(Icons.grid_view_outlined, size: 20),
    label: const Text('Ir a productos'),
  );
}
