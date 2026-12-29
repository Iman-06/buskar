// lib/core/widgets/adaptive_image.dart
import 'package:flutter/material.dart';

/// Widget that can load images from either network URLs or asset paths
class AdaptiveImage extends StatelessWidget {
  const AdaptiveImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.loadingBuilder,
    this.errorBuilder,
  });

  final String imagePath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final ImageLoadingBuilder? loadingBuilder;
  final ImageErrorWidgetBuilder? errorBuilder;

  bool get isAsset => imagePath.startsWith('asset:') || imagePath.startsWith('assets/');

  String get assetPath {
    if (imagePath.startsWith('asset:')) {
      return imagePath.substring(6); // Remove 'asset:' prefix
    }
    return imagePath;
  }

  @override
  Widget build(BuildContext context) {
    if (isAsset) {
      return Image.asset(
        assetPath,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: errorBuilder ??
            (context, error, stackTrace) => Container(
                  color: Colors.black12,
                  child: const Center(child: Icon(Icons.image_not_supported_outlined)),
                ),
      );
    } else {
      return Image.network(
        imagePath,
        fit: fit,
        width: width,
        height: height,
        loadingBuilder: loadingBuilder,
        errorBuilder: errorBuilder ??
            (context, error, stackTrace) => Container(
                  color: Colors.black12,
                  child: const Center(child: Icon(Icons.image_not_supported_outlined)),
                ),
      );
    }
  }
}

