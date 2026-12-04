import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../widgets/ddt_icon.dart';

class DdtSegmentedControlSegment<T> {
  const DdtSegmentedControlSegment({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Modern desktop web segmented selector (recessed track + elevated active pill).
class DdtSegmentedControl<T> extends StatelessWidget {
  const DdtSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });

  static const double _pillRadius = 999;
  static const double _segmentPaddingHorizontal = 6.5;
  static const double _segmentPaddingVertical = 2.5;
  static const double _segmentPaddingHorizontalCompact = 5;
  static const double _segmentPaddingVerticalCompact = 1.5;

  /// Painted height of the track, including its border.
  static double barHeight(BuildContext context, {bool compact = false}) {
    final font = compact ? DdtTypography.microSize : DdtTypography.labelSmallSize;
    final segmentPad = compact
        ? _segmentPaddingVerticalCompact
        : _segmentPaddingVertical;
    final trackPad = compact ? 2.0 : 3.0;
    final painter = TextPainter(
      text: TextSpan(
        text: 'Ag',
        style: DdtTheme.style(fontSize: font, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.height + segmentPad * 2 + trackPad * 2 + 2;
  }

  final List<DdtSegmentedControlSegment<T>> segments;
  final T? selected;
  final ValueChanged<T> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.white.withValues(alpha: 0.56);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.11)
        : DdtTheme.lightBorderSubtle.withValues(alpha: 0.90);
    final resolvedRadius = BorderRadius.circular(_pillRadius);

    return ClipRRect(
      borderRadius: resolvedRadius,
      child: DdtTheme.frost(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: EdgeInsets.all((compact ? 2 : 3).w),
          decoration: BoxDecoration(
            color: trackColor,
            borderRadius: resolvedRadius,
            border: Border.all(color: borderColor, width: DdtTheme.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0) SizedBox(width: 2.w),
                _DdtSegmentedControlItem<T>(
                  segment: segments[i],
                  isSelected: segments[i].value == selected,
                  compact: compact,
                  onTap: () => onChanged(segments[i].value),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DdtSegmentedControlItem<T> extends StatefulWidget {
  const _DdtSegmentedControlItem({
    required this.segment,
    required this.isSelected,
    required this.onTap,
    this.compact = false,
  });

  final DdtSegmentedControlSegment<T> segment;
  final bool isSelected;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_DdtSegmentedControlItem<T>> createState() =>
      _DdtSegmentedControlItemState<T>();
}

class _DdtSegmentedControlItemState<T>
    extends State<_DdtSegmentedControlItem<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = widget.isSelected;
    final hovered = _hovered;

    final foregroundColor = isSelected
        ? (isDark ? DdtTheme.accentColor : DdtTheme.primaryColor)
        : (hovered
              ? DdtTheme.textPrimary(context)
              : DdtTheme.textMuted(context));

    final backgroundColor = isSelected
        ? DdtTheme.primaryColor.withValues(
            alpha: isDark ? (hovered ? 0.24 : 0.18) : (hovered ? 0.15 : 0.10),
          )
        : (isDark
              ? Colors.white.withValues(alpha: hovered ? 0.07 : 0.0)
              : DdtTheme.primaryColor.withValues(alpha: hovered ? 0.09 : 0.0));

    final borderColor = isSelected
        ? DdtTheme.primaryColor.withValues(alpha: isDark ? 0.32 : 0.20)
        : DdtTheme.primaryColor.withValues(alpha: 0.0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: DdtTheme.selectionAnimationDuration,
          curve: DdtTheme.selectionAnimationCurve,
          padding: EdgeInsets.symmetric(
            horizontal:
                (widget.compact
                        ? DdtSegmentedControl._segmentPaddingHorizontalCompact
                        : DdtSegmentedControl._segmentPaddingHorizontal)
                    .w,
            vertical:
                (widget.compact
                        ? DdtSegmentedControl._segmentPaddingVerticalCompact
                        : DdtSegmentedControl._segmentPaddingVertical)
                    .h,
          ),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(DdtSegmentedControl._pillRadius),
            border: Border.all(color: borderColor, width: DdtTheme.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.segment.icon != null) ...[
                DdtIcon(
                  widget.segment.icon!,
                  size: (widget.compact ? 12 : 13).sp,
                  color: foregroundColor,
                ),
                SizedBox(width: (widget.compact ? 4 : 6).w),
              ],
              Text(
                widget.segment.label,
                style: DdtTheme.style(
                  fontSize: widget.compact
                      ? DdtTypography.microSize
                      : DdtTypography.labelSmallSize,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: foregroundColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
