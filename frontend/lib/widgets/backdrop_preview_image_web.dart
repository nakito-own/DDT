import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:web/web.dart' as web;

import '../config/login_background_config.dart';

/// Превью фона через `<img>`: браузер показывает файл без CORS.
class BackdropPreviewImage extends StatefulWidget {
  const BackdropPreviewImage({super.key, required this.url});

  final String url;

  /// Растворяет края миниатюр, которые уехали в боковые зоны ленты.
  /// [ShaderMask] их не достаёт: картинка лежит отдельным слоем браузера.
  static void syncEdgeFade({required Rect strip, required double fade}) {
    _BackdropThumbs.syncEdgeFade(strip: strip, fade: fade);
  }

  @override
  State<BackdropPreviewImage> createState() => _BackdropPreviewImageState();
}

class _BackdropPreviewImageState extends State<BackdropPreviewImage> {
  late String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = _BackdropThumbs.viewTypeFor(widget.url);
  }

  @override
  void didUpdateWidget(BackdropPreviewImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url == widget.url) return;
    setState(() => _viewType = _BackdropThumbs.viewTypeFor(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(
      viewType: _viewType,
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
    );
  }
}

class _BackdropThumbs {
  _BackdropThumbs._();

  static final Map<String, String> _viewTypes = {};
  static final Map<String, web.HTMLElement> _roots = {};
  static int _sequence = 0;

  static String viewTypeFor(String url) {
    final existing = _viewTypes[url];
    if (existing != null) return existing;

    var viewType = 'ddt-backdrop-thumb-$_sequence-${url.hashCode}';
    _sequence++;
    final added = ui_web.platformViewRegistry.registerViewFactory(viewType, (
      _,
    ) {
      return _create(url);
    });
    if (!added) {
      viewType = '$viewType-${DateTime.now().microsecondsSinceEpoch}';
      ui_web.platformViewRegistry.registerViewFactory(viewType, (_) {
        return _create(url);
      });
    }
    _viewTypes[url] = viewType;
    return viewType;
  }

  static web.HTMLElement _create(String url) {
    final image = web.HTMLImageElement()
      ..alt = ''
      ..referrerPolicy = 'no-referrer'
      ..decoding = 'async'
      ..draggable = false
      ..src = url;
    final blur = LoginBackgroundConfig.previewBlurSigma.toStringAsFixed(0);
    image.style
      ..position = 'absolute'
      ..top = '0'
      ..left = '0'
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'cover'
      ..pointerEvents = 'none'
      ..transformOrigin = 'center center'
      ..transform = 'scale(1.35)'
      ..filter = 'blur(${blur}px)';

    final root = web.HTMLDivElement()..className = 'ddt-backdrop-thumb';
    root.style
      ..width = '100%'
      ..height = '100%'
      ..overflow = 'hidden'
      ..pointerEvents = 'none'
      ..position = 'relative';
    root.append(image);
    _roots[url] = root;
    return root;
  }

  static void syncEdgeFade({required Rect strip, required double fade}) {
    if (strip.width <= 0) return;
    _passPointersThrough();
    for (final root in _roots.values) {
      final host = root.parentElement;
      if (host == null) continue;
      final rect = host.getBoundingClientRect();
      _applyViewportMask(
        root,
        dx: rect.left - strip.left,
        stripWidth: strip.width,
        fade: fade,
      );
    }
  }

  /// Градиент задан в пикселях карточки и всегда одной ширины.
  /// Скролл только сдвигает его относительно списка, не растягивая.
  static void _applyViewportMask(
    web.HTMLElement element, {
    required double dx,
    required double stripWidth,
    required double fade,
  }) {
    if (stripWidth <= 1 || fade <= 0) {
      _setMask(element, image: 'none');
      return;
    }
    final leftTransparent = (-dx).toStringAsFixed(1);
    final leftOpaque = (fade - dx).toStringAsFixed(1);
    final rightOpaque = (stripWidth - fade - dx).toStringAsFixed(1);
    final rightTransparent = (stripWidth - dx).toStringAsFixed(1);
    _setMask(
      element,
      image:
          'linear-gradient(to right, transparent ${leftTransparent}px, #000 ${leftOpaque}px, #000 ${rightOpaque}px, transparent ${rightTransparent}px)',
    );
  }

  static void _setMask(web.HTMLElement element, {required String image}) {
    element.style.setProperty('mask-image', image);
    element.style.setProperty('mask-size', '100% 100%');
    element.style.setProperty('mask-repeat', 'no-repeat');
    element.style.setProperty('mask-position', '0 0');
    element.style.setProperty('-webkit-mask-image', image);
    element.style.setProperty('-webkit-mask-size', '100% 100%');
    element.style.setProperty('-webkit-mask-repeat', 'no-repeat');
    element.style.setProperty('-webkit-mask-position', '0 0');
  }

  static void _passPointersThrough() {
    final nodes = web.document.querySelectorAll('.ddt-backdrop-thumb');
    for (var i = 0; i < nodes.length; i++) {
      final thumb = nodes.item(i);
      if (thumb == null) continue;
      final platformView = (thumb as web.Element).parentElement;
      if (platformView == null) continue;
      (platformView as web.HTMLElement).style.pointerEvents = 'none';
      final slotName = platformView.getAttribute('slot');
      if (slotName == null || slotName.isEmpty) continue;
      final slot = web.document
          .querySelector('flutter-view')
          ?.shadowRoot
          ?.querySelector('slot[name="$slotName"]');
      final slotHost = slot?.parentElement;
      if (slotHost == null) continue;
      (slotHost as web.HTMLElement).style.pointerEvents = 'none';
    }
  }
}
