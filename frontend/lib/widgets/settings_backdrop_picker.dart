import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../blocs/theme/theme_bloc.dart';
import '../config/login_background_config.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import 'backdrop_preview_image.dart';

/// Горизонтальный выбор фона для текущей темы: цвет или фото из её списка.
class SettingsBackdropPicker extends StatelessWidget {
  const SettingsBackdropPicker({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      buildWhen: (previous, current) =>
          previous.mode != current.mode ||
          previous.lightBackdrop != current.lightBackdrop ||
          previous.darkBackdrop != current.darkBackdrop,
      builder: (context, themeState) {
        final isDark = themeState.isDarkMode;
        final urls = LoginBackgroundConfig.urlsFor(isDark: isDark);
        final selectedUrl = LoginBackgroundConfig.resolveUrl(
          isDark: isDark,
          stored: themeState.backdropFor(isDark),
        );
        final options = <_BackdropOption>[
          const _BackdropOption.solid(),
          for (final url in urls) _BackdropOption.image(url),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Фон',
              style: DdtTheme.style(
                fontSize: DdtTypography.bodySize,
                fontWeight: FontWeight.w500,
                color: DdtTheme.taskCardTextPrimary(context),
              ),
            ),
            SizedBox(height: 2.h),
            Text(
              isDark ? 'Картинки тёмной темы' : 'Картинки светлой темы',
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSmallSize,
                color: DdtTheme.taskCardTextSecondary(context),
              ),
            ),
            SizedBox(height: 10.h),
            _BackdropStrip(
              key: ValueKey(isDark),
              options: options,
              selectedUrl: selectedUrl,
              isDark: isDark,
              onSelected: (value) {
                context.read<ThemeBloc>().add(
                  ThemeBackdropChanged(isDark: isDark, value: value),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _BackdropOption {
  const _BackdropOption.solid() : url = null;

  const _BackdropOption.image(this.url);

  final String? url;

  String get storageValue => url ?? LoginBackgroundConfig.solidBackdropId;
}

class _BackdropStrip extends StatefulWidget {
  const _BackdropStrip({
    super.key,
    required this.options,
    required this.selectedUrl,
    required this.isDark,
    required this.onSelected,
  });

  final List<_BackdropOption> options;
  final String? selectedUrl;
  final bool isDark;
  final ValueChanged<String> onSelected;

  @override
  State<_BackdropStrip> createState() => _BackdropStripState();
}

class _BackdropStripState extends State<_BackdropStrip> {
  final ScrollController _controller = ScrollController();
  final GlobalKey _stripKey = GlobalKey();
  double _fade = 28;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncEdgeFade);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdgeFade());
  }

  @override
  void didUpdateWidget(covariant _BackdropStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdgeFade());
  }

  @override
  void dispose() {
    _controller.removeListener(_syncEdgeFade);
    _controller.dispose();
    super.dispose();
  }

  void _syncEdgeFade() {
    if (!mounted) return;
    final box = _stripKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    BackdropPreviewImage.syncEdgeFade(strip: origin & box.size, fade: _fade);
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_controller.hasClients) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (claimed) {
      if (!_controller.hasClients || claimed is! PointerScrollEvent) return;
      final delta = claimed.scrollDelta.dx.abs() > claimed.scrollDelta.dy.abs()
          ? claimed.scrollDelta.dx
          : claimed.scrollDelta.dy;
      final position = _controller.position;
      _controller.jumpTo(
        (_controller.offset + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final fade = 56.w;
    final inset = 28.w;
    final cardHeight = 84.h;
    _fade = fade;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdgeFade());

    return SizedBox(
      key: _stripKey,
      height: cardHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.maxWidth;
          final gap = 10.w;
          const visible = 2.35;
          final inner = math.max(viewport - inset * 2, 1.0);
          final cardWidth = ((inner - gap * (visible - 1)) / visible).clamp(
            112.0,
            196.0,
          );
          return _buildStrip(
            context,
            fade: fade,
            inset: inset,
            gap: gap,
            cardWidth: cardWidth,
          );
        },
      ),
    );
  }

  Widget _buildStrip(
    BuildContext context, {
    required double fade,
    required double inset,
    required double gap,
    required double cardWidth,
  }) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final width = math.max(bounds.width, 1);
        final stop = (fade / width).clamp(0.0, 0.45);
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0, stop, 1 - stop, 1],
        ).createShader(bounds);
      },
      child: Listener(
        onPointerSignal: _onPointerSignal,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            scrollbars: false,
            dragDevices: const {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: ListView.separated(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: inset),
            itemCount: widget.options.length,
            separatorBuilder: (_, _) => SizedBox(width: gap),
            itemBuilder: (context, index) {
              final option = widget.options[index];
              final selected = option.url == widget.selectedUrl;
              return _BackdropCard(
                key: ValueKey(option.storageValue),
                width: cardWidth,
                selected: selected,
                onTap: () => widget.onSelected(option.storageValue),
                child: SizedBox.expand(
                  child: option.url == null
                      ? _SolidPreview(isDark: widget.isDark)
                      : BackdropPreviewImage(
                          key: ValueKey(option.url),
                          url: option.url!,
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BackdropCard extends StatelessWidget {
  const _BackdropCard({
    super.key,
    required this.width,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final double width;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).brightness == Brightness.dark
        ? DdtTheme.accentColor
        : DdtTheme.primaryColor;

    return SizedBox(
      width: width,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: DdtTheme.selectionAnimationDuration,
            curve: DdtTheme.selectionAnimationCurve,
            padding: EdgeInsets.all(selected ? 2 : 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(
                color: selected ? accent : DdtTheme.borderSubtle(context),
                width: selected ? 2 : DdtTheme.borderWidth,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9.r),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _SolidPreview extends StatelessWidget {
  const _SolidPreview({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final fill = isDark ? DdtTheme.darkBackground : DdtTheme.lightBackground;
    return ColoredBox(
      color: fill,
      child: Center(
        child: Text(
          'Цвет',
          style: DdtTheme.style(
            fontSize: DdtTypography.labelSmallSize,
            fontWeight: FontWeight.w600,
            color: isDark
                ? Colors.white.withValues(alpha: 0.82)
                : DdtTheme.taskCardTextSecondary(context),
          ),
        ),
      ),
    );
  }
}
