import 'package:flutter/material.dart';

/// Displays existing local assets or API image URLs with the same layout.
class SourceImage extends StatelessWidget {
  const SourceImage({
    super.key,
    required this.source,
    this.width,
    this.height,
    this.semanticLabel,
    this.excludeFromSemantics = false,
    this.fit = BoxFit.contain,
  });
  final String? source;
  final double? width;
  final double? height;
  final String? semanticLabel;
  final bool excludeFromSemantics;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final fallback = SizedBox(
      width: width,
      height: height,
      child: Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: 32,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
    final path = source;
    if (path == null || path.isEmpty) {
      return Semantics(
        label: excludeFromSemantics ? null : semanticLabel,
        excludeSemantics: true,
        child: fallback,
      );
    }
    final uri = Uri.tryParse(path);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      return Image.network(
        path,
        cacheWidth: width?.isFinite == true
            ? (width! * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
                1,
                1600,
              )
            : null,
        cacheHeight: width?.isFinite != true && height?.isFinite == true
            ? (height! * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
                1,
                1600,
              )
            : null,
        width: width,
        height: height,
        fit: fit,
        semanticLabel: semanticLabel,
        excludeFromSemantics: excludeFromSemantics,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : fallback,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    return Image.asset(
      path,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
