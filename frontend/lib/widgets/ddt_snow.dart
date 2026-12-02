import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/theme/theme_bloc.dart';

/// Сезонное оформление. Поставьте `false`, чтобы убрать снег.
const bool ddtSnowEnabled = true;

/// Падающие снежинки. [back] — слой над фоном: крупнее, медленнее и слегка размыт.
class DdtSnowLayer extends StatefulWidget {
  const DdtSnowLayer({super.key, required this.back});

  final bool back;

  @override
  State<DdtSnowLayer> createState() => _DdtSnowLayerState();
}

class _Flake {
  const _Flake({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.spin,
    required this.sway,
    required this.swaySpeed,
    required this.phase,
    required this.opacity,
  });

  final double x;
  final double y;
  final double size;
  final double speed;
  final double spin;
  final double sway;
  final double swaySpeed;
  final double phase;
  final double opacity;
}

class _SnowClock extends ChangeNotifier {
  Duration elapsed = Duration.zero;

  void advance(Duration value) {
    elapsed = value;
    notifyListeners();
  }
}

class _DdtSnowLayerState extends State<DdtSnowLayer>
    with SingleTickerProviderStateMixin {
  late List<_Flake> _flakes = _makeFlakes(widget.back);
  late Float32List _transforms = Float32List(_flakes.length * 4);
  final _clock = _SnowClock();
  Ticker? _ticker;
  _SnowAtlas? _atlas;
  double? _atlasDpr;
  Color? _atlasColor;
  double? _atlasOpacityScale;

  @override
  void didUpdateWidget(DdtSnowLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.back == widget.back) return;
    _flakes = _makeFlakes(widget.back);
    _transforms = Float32List(_flakes.length * 4);
    _disposeAtlas();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && _ticker == null) {
      _ticker = createTicker(_clock.advance)..start();
    } else if (!animate && _ticker != null) {
      _ticker!.dispose();
      _ticker = null;
      _clock.advance(Duration.zero);
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _clock.dispose();
    _disposeAtlas();
    super.dispose();
  }

  void _disposeAtlas() {
    _atlas?.dispose();
    _atlas = null;
    _atlasDpr = null;
    _atlasColor = null;
    _atlasOpacityScale = null;
  }

  void _ensureAtlas(double dpr, Color color, double opacityScale) {
    if (_atlas != null &&
        _atlasDpr == dpr &&
        _atlasColor == color &&
        _atlasOpacityScale == opacityScale) {
      return;
    }
    _disposeAtlas();
    _atlas = _SnowAtlas.build(
      flakes: _flakes,
      blurred: widget.back,
      dpr: dpr,
      color: color,
      opacityScale: opacityScale,
    );
    _atlasDpr = dpr;
    _atlasColor = color;
    _atlasOpacityScale = opacityScale;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? const Color(0xFFA7B0BE) : Colors.white;
    final opacityScale = isDark ? 0.72 : 2.35;
    _ensureAtlas(MediaQuery.devicePixelRatioOf(context), color, opacityScale);
    return RepaintBoundary(
      child: CustomPaint(
        willChange: true,
        painter: _SnowPainter(
          clock: _clock,
          flakes: _flakes,
          atlas: _atlas!,
          transforms: _transforms,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

List<_Flake> _makeFlakes(bool back) {
  final random = math.Random(back ? 7 : 21);
  final count = back ? 28 : 42;
  return [
    for (var i = 0; i < count; i++)
      _Flake(
        x: random.nextDouble(),
        y: random.nextDouble(),
        size: back ? 5 + random.nextDouble() * 4 : 3 + random.nextDouble() * 3,
        speed: back
            ? 0.018 + random.nextDouble() * 0.02
            : 0.035 + random.nextDouble() * 0.045,
        spin: (random.nextBool() ? 1 : -1) * (0.35 + random.nextDouble() * 0.85),
        sway: 0.012 + random.nextDouble() * (back ? 0.02 : 0.035),
        swaySpeed: 0.4 + random.nextDouble() * 0.8,
        phase: random.nextDouble() * math.pi * 2,
        opacity: back
            ? 0.16 + random.nextDouble() * 0.12
            : 0.26 + random.nextDouble() * 0.16,
      ),
  ];
}

/// Снежинка радиусом 1: шестиугольник в центре, два яруса веток и кант на кончике.
final Path _snowflakePath = _buildSnowflake();

Path _buildSnowflake() {
  final path = Path();
  const radius = 1.0;
  const hub = 0.11;
  for (var side = 0; side < 6; side++) {
    final angle = side * math.pi / 3 - math.pi / 2;
    final x = math.cos(angle) * hub;
    final y = math.sin(angle) * hub;
    if (side == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();

  for (var arm = 0; arm < 6; arm++) {
    final angle = arm * math.pi / 3 - math.pi / 2;
    final tipX = math.cos(angle) * radius;
    final tipY = math.sin(angle) * radius;
    path.moveTo(0, 0);
    path.lineTo(tipX, tipY);

    const tipInset = 0.18;
    const tipSpread = 0.16;
    final neckX = math.cos(angle) * (radius - tipInset);
    final neckY = math.sin(angle) * (radius - tipInset);
    for (final side in [1.0, -1.0]) {
      path.moveTo(tipX, tipY);
      path.lineTo(
        neckX + math.cos(angle + side * math.pi / 2) * tipSpread,
        neckY + math.sin(angle + side * math.pi / 2) * tipSpread,
      );
    }

    for (final station in [0.4, 0.7]) {
      final originX = math.cos(angle) * radius * station;
      final originY = math.sin(angle) * radius * station;
      final length = station == 0.4 ? 0.22 : 0.34;
      for (final turn in [0.9, -0.9]) {
        final branchAngle = angle + turn;
        final endX = originX + math.cos(branchAngle) * length;
        final endY = originY + math.sin(branchAngle) * length;
        path.moveTo(originX, originY);
        path.lineTo(endX, endY);
        if (station == 0.7) {
          final midX = originX + math.cos(branchAngle) * length * 0.58;
          final midY = originY + math.sin(branchAngle) * length * 0.58;
          final twigAngle = branchAngle + (turn > 0 ? 0.75 : -0.75);
          path.moveTo(midX, midY);
          path.lineTo(
            midX + math.cos(twigAngle) * 0.13,
            midY + math.sin(twigAngle) * 0.13,
          );
        }
      }
    }
  }
  return path;
}

/// Радиус геометрии снежинки в единицах пути, с запасом на штрих.
const double _pathRadius = 1.6;

/// Лишние пиксели спрайта на каждую физическую точку. Тонкий штрих не ломается при повороте.
const double _spriteSupersample = 2;

/// Тот же радиус, что раньше давал размытие заднего слоя на 1.4.
const double _backBlurSigma = 1.4;

final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.medium;

/// Снежинки один раз рисуются в атлас. Кадр только подставляет положение и поворот.
class _SnowAtlas {
  _SnowAtlas({
    required this.image,
    required this.rects,
    required this.scales,
    required this.anchorsX,
    required this.anchorsY,
  });

  final ui.Image image;
  final Float32List rects;
  final Float32List scales;
  final Float32List anchorsX;
  final Float32List anchorsY;

  static _SnowAtlas build({
    required List<_Flake> flakes,
    required bool blurred,
    required double dpr,
    required Color color,
    required double opacityScale,
  }) {
    final count = flakes.length;
    final rects = Float32List(count * 4);
    final scales = Float32List(count);
    final anchorsX = Float32List(count);
    final anchorsY = Float32List(count);
    final sides = List<double>.filled(count, 0);
    final pixelRatio = dpr * _spriteSupersample;
    final blurPad = blurred ? _backBlurSigma * pixelRatio * 3 : 2.0;

    for (var i = 0; i < count; i++) {
      final raster = flakes[i].size * pixelRatio;
      sides[i] = ((_pathRadius * raster) + blurPad) * 2;
    }

    const gutter = 2.0;
    const maxRowWidth = 4096.0;
    var cursorX = 0.0;
    var cursorY = 0.0;
    var rowHeight = 0.0;
    var atlasWidth = 0.0;
    var atlasHeight = 0.0;
    final lefts = List<double>.filled(count, 0);
    final tops = List<double>.filled(count, 0);

    for (var i = 0; i < count; i++) {
      final side = sides[i];
      if (cursorX > 0 && cursorX + side > maxRowWidth) {
        cursorX = 0;
        cursorY += rowHeight + gutter;
        rowHeight = 0;
      }
      lefts[i] = cursorX;
      tops[i] = cursorY;
      cursorX += side + gutter;
      if (side > rowHeight) rowHeight = side;
      if (cursorX - gutter > atlasWidth) atlasWidth = cursorX - gutter;
      final bottom = cursorY + rowHeight;
      if (bottom > atlasHeight) atlasHeight = bottom;
    }

    final width = math.max(1, atlasWidth.ceil());
    final height = math.max(1, atlasHeight.ceil());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..strokeWidth = 0.1;

    for (var i = 0; i < count; i++) {
      final side = sides[i];
      final left = lefts[i];
      final top = tops[i];
      rects[i * 4] = left;
      rects[i * 4 + 1] = top;
      rects[i * 4 + 2] = left + side;
      rects[i * 4 + 3] = top + side;
      scales[i] = 1 / pixelRatio;
      anchorsX[i] = side / 2;
      anchorsY[i] = side / 2;

      canvas.save();
      canvas.translate(left + side / 2, top + side / 2);
      if (blurred) {
        final sigma = _backBlurSigma * pixelRatio;
        canvas.saveLayer(
          Rect.fromLTWH(-side / 2, -side / 2, side, side),
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.decal,
            ),
        );
      }
      canvas.scale(flakes[i].size * pixelRatio);
      stroke.color = color.withValues(
        alpha: (flakes[i].opacity * opacityScale).clamp(0, 1),
      );
      canvas.drawPath(_snowflakePath, stroke);
      if (blurred) canvas.restore();
      canvas.restore();
    }

    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return _SnowAtlas(
      image: image,
      rects: rects,
      scales: scales,
      anchorsX: anchorsX,
      anchorsY: anchorsY,
    );
  }

  void dispose() => image.dispose();
}

class _SnowPainter extends CustomPainter {
  _SnowPainter({
    required this.clock,
    required this.flakes,
    required this.atlas,
    required this.transforms,
  }) : super(repaint: clock);

  final _SnowClock clock;
  final List<_Flake> flakes;
  final _SnowAtlas atlas;
  final Float32List transforms;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final seconds = clock.elapsed.inMicroseconds / 1000000;
    final span = size.height + 48;
    final scales = atlas.scales;
    final anchorsX = atlas.anchorsX;
    final anchorsY = atlas.anchorsY;
    for (var i = 0; i < flakes.length; i++) {
      final flake = flakes[i];
      final distance = (flake.y * span + seconds * flake.speed * span) % span;
      final y = distance - 24;
      final x =
          (flake.x +
              math.sin(seconds * flake.swaySpeed + flake.phase) * flake.sway) *
          size.width;
      final scale = scales[i];
      final rotation = seconds * flake.spin + flake.phase;
      final cosR = math.cos(rotation) * scale;
      final sinR = math.sin(rotation) * scale;
      final anchorX = anchorsX[i];
      final anchorY = anchorsY[i];
      final offset = i * 4;
      transforms[offset] = cosR;
      transforms[offset + 1] = sinR;
      transforms[offset + 2] = x + -cosR * anchorX + sinR * anchorY;
      transforms[offset + 3] = y + -sinR * anchorX - cosR * anchorY;
    }
    canvas.drawRawAtlas(
      atlas.image,
      transforms,
      atlas.rects,
      null,
      null,
      null,
      _atlasPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) {
    return oldDelegate.flakes != flakes || oldDelegate.atlas != atlas;
  }
}

/// Тонкий белый сугроб по верхнему краю аппбара.
class DdtAppBarSnow extends StatelessWidget {
  const DdtAppBarSnow({super.key});

  static const double height = 12;

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<ThemeBloc, bool>(
      (bloc) => bloc.state.snowEnabled,
    );
    if (!ddtSnowEnabled || !enabled) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? const Color(0x59FFFFFF) : const Color(0xCC5279C7);
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _AppBarSnowPainter(color)),
      ),
    );
  }
}

class _AppBarSnowPainter extends CustomPainter {
  const _AppBarSnowPainter(this.color);

  final Color color;

  static const List<double> _mounds = [
    4.5, 8, 5, 10, 6.5, 9, 4, 7.5, 11, 5.5, 8.5, 4.2, 7, 9.5, 5,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final path = Path()..moveTo(0, 0)..lineTo(0, 1.6);
    final step = size.width / _mounds.length;
    for (var i = 0; i < _mounds.length; i++) {
      final next = step * (i + 1);
      final crest = _mounds[i].clamp(2.0, size.height);
      path.quadraticBezierTo(step * i + step * 0.55, crest, next, i.isEven ? 2 : 3);
    }
    path.lineTo(size.width, 0);
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AppBarSnowPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
