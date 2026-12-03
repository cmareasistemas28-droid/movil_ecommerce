import 'package:flutter/material.dart';

import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/source_image.dart';
import '../../domain/entities/return_draft.dart';

class ReturnInfo extends StatelessWidget {
  const ReturnInfo({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.info_outline_rounded,
  });
  final String title, message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => AccountCard(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                message,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class ReturnBadge extends StatelessWidget {
  const ReturnBadge({super.key, required this.label, this.color});
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = color == null
        ? theme.colorScheme.onSurfaceVariant
        : theme.brightness == Brightness.dark
        ? Color.lerp(color, Colors.white, .55)!
        : color!;
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: foreground.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: foreground,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class ReturnProductSummary extends StatelessWidget {
  const ReturnProductSummary({super.key, required this.draft});
  final ReturnDraft draft;
  @override
  Widget build(BuildContext context) => AccountCard(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SourceImage(
          source: draft.product.imageAsset,
          width: 64,
          height: 68,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                draft.product.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text('Pedido ${draft.orderId}'),
              const SizedBox(height: 4),
              Text('Cantidad: ${draft.quantity}'),
            ],
          ),
        ),
      ],
    ),
  );
}

class ReturnField extends StatelessWidget {
  const ReturnField(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );
}
