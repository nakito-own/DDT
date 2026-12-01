import 'package:flutter/widgets.dart';

/// Cupertino icon centered in a square slot.
///
/// Every glyph uses the same box for a given [size], so icons that sit next
/// to each other stay the same size even when their strokes do not fill the
/// em square equally.
class DdtIcon extends StatelessWidget {
  const DdtIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.fitParent = false,
  });

  /// Glyph scale inside the layout slot. Call sites that divide by this
  /// constant are asking for the on-screen size, not the slot.
  static const double visualScale = 0.92;

  final IconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  /// When true, centers the glyph inside the parent (e.g. circular avatars,
  /// toolbar chips). When false, reserves a square box of [layoutSize].
  final bool fitParent;

  double _layoutSize(BuildContext context) {
    return size ?? IconTheme.of(context).size ?? kDefaultFontSize;
  }

  double _glyphSize(BuildContext context) => _layoutSize(context) * visualScale;

  Widget _buildGlyph(BuildContext context) {
    return Icon(
      icon,
      size: _glyphSize(context),
      color: color,
      semanticLabel: semanticLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final glyph = FittedBox(
      fit: BoxFit.scaleDown,
      child: _buildGlyph(context),
    );

    if (fitParent) {
      return Center(child: glyph);
    }

    final slot = _layoutSize(context);
    return SizedBox(
      width: slot,
      height: slot,
      child: Center(child: glyph),
    );
  }
}
