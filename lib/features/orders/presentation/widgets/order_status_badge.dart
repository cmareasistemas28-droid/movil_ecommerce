import 'package:flutter/material.dart';

import '../../domain/entities/customer_order.dart';

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});
  final OrderStatus status;

  static Color colorOf(BuildContext context, OrderStatus status) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (status) {
      OrderStatus.received =>
        dark ? Colors.blue.shade200 : Colors.blue.shade800,
      OrderStatus.preparing =>
        dark ? Colors.amber.shade200 : const Color(0xFF945600),
      OrderStatus.ready => dark ? Colors.teal.shade200 : Colors.teal.shade800,
      OrderStatus.onTheWay =>
        dark ? Colors.deepPurple.shade200 : Colors.deepPurple.shade700,
      OrderStatus.delivered =>
        dark ? Colors.green.shade200 : Colors.green.shade800,
    };
  }

  @override
  Widget build(BuildContext context) {
    final color = colorOf(context, status);
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: .20)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            status.label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
