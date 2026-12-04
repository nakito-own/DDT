import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/login_background_config.dart';

/// Превью фона вне браузера: картинка грузится байтами и блюрится Flutter.
class BackdropPreviewImage extends StatelessWidget {
  const BackdropPreviewImage({super.key, required this.url});

  final String url;

  static void syncEdgeFade({required Rect strip, required double fade}) {}

  @override
  Widget build(BuildContext context) {
    final sigma = LoginBackgroundConfig.previewBlurSigma;
    return ImageFiltered(
      imageFilter: ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.decal,
      ),
      child: Transform.scale(
        scale: 1.35,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.low,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
        ),
      ),
    );
  }
}
