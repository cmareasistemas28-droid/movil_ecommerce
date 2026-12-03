import 'package:flutter/material.dart';

class CustomerAvatar extends StatelessWidget {
  const CustomerAvatar({
    super.key,
    this.photo,
    this.initials = '',
    required this.size,
    required this.color,
  });
  final String? photo;
  final String initials;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: color,
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            color: Colors.white,
            fontSize: size * .35,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    final uri = Uri.tryParse(photo ?? '');
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: uri?.scheme == 'https'
            ? Image.network(
                photo!,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : fallback,
              )
            : fallback,
      ),
    );
  }
}
