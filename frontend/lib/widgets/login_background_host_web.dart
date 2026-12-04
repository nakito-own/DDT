import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:web/web.dart' as web;

/// Картинка фона — обычный `<img>` внутри сцены Flutter.
///
/// Браузер качает файл напрямую с источника, без CORS и без прокси.
/// Слой лежит под интерфейсом, поэтому фото видно и на входе, и в приложении.
class LoginBackgroundHost {
  static final ValueNotifier<String?> failedUrl = ValueNotifier<String?>(null);

  static String viewType = 'ddt-login-background';

  static web.HTMLImageElement? _shown;
  static web.HTMLImageElement? _incoming;
  static String? _shownUrl;
  static String? _incomingUrl;
  static _BackgroundFrame? _frame;
  static bool _registered = false;

  static void preload(String url) {
    if (url.isEmpty) return;
    web.HTMLImageElement()
      ..referrerPolicy = 'no-referrer'
      ..decoding = 'async'
      ..src = url;
  }

  static void ensureRegistered() {
    if (_registered) return;
    _registered = true;
    final added = ui_web.platformViewRegistry.registerViewFactory(viewType, (
      _,
    ) {
      return _createView();
    });
    if (added) return;
    // Hot restart keeps the previous factory. Register a fresh view type.
    viewType = 'ddt-login-background-${DateTime.now().microsecondsSinceEpoch}';
    ui_web.platformViewRegistry.registerViewFactory(viewType, (_) {
      return _createView();
    });
  }

  static void sync({
    required String? url,
    required double blurSigma,
    required double scale,
  }) {
    _frame = _BackgroundFrame(url: url, blurSigma: blurSigma, scale: scale);
    _apply();
    _passPointersThrough();
  }

  static web.HTMLImageElement _makeImage() {
    final image = web.HTMLImageElement()
      ..alt = ''
      ..referrerPolicy = 'no-referrer'
      ..decoding = 'async'
      ..draggable = false;
    image.style
      ..position = 'absolute'
      ..objectFit = 'cover'
      ..pointerEvents = 'none'
      ..transformOrigin = 'center center'
      ..opacity = '0';
    return image;
  }

  static web.HTMLElement _createView() {
    final shown = _makeImage();
    final incoming = _makeImage();
    final root = web.HTMLDivElement()..className = 'ddt-login-background';
    root.style
      ..width = '100%'
      ..height = '100%'
      ..overflow = 'hidden'
      ..pointerEvents = 'none'
      ..position = 'relative'
      ..backgroundColor = 'transparent';
    root.append(shown);
    root.append(incoming);

    _shown = shown;
    _incoming = incoming;
    _shownUrl = null;
    _incomingUrl = null;
    _bind(shown);
    _bind(incoming);
    _apply();
    return root;
  }

  static void _bind(web.HTMLImageElement image) {
    image.addEventListener(
      'load',
      ((web.Event _) {
        if (image != _incoming) return;
        final url = _incomingUrl;
        if (url == null || image.getAttribute('src') != url) return;
        if (image.naturalWidth == 0) return;
        _commitIncoming();
      }).toJS,
    );
    image.addEventListener(
      'error',
      ((web.Event _) {
        if (image != _incoming) return;
        final url = _incomingUrl;
        if (url == null || image.getAttribute('src') != url) return;
        image.style.opacity = '0';
        _incomingUrl = null;
        if (failedUrl.value != url) {
          failedUrl.value = url;
        }
      }).toJS,
    );
  }

  /// Новое фото остаётся скрытым, пока браузер его не догрузит.
  /// До этого на экране остаётся предыдущий кадр.
  static void _commitIncoming() {
    final incoming = _incoming;
    final shown = _shown;
    final url = _incomingUrl;
    if (incoming == null || shown == null || url == null) return;
    if (incoming.getAttribute('src') != url || incoming.naturalWidth == 0) {
      return;
    }
    // z-index у <img> поднимает фото над всем холстом Flutter: слот
    // платформенного вида живёт вне сцены. Порядок в DOM держит новый кадр сверху.
    incoming.parentElement?.append(incoming);
    incoming.style.opacity = '1';
    shown.style.opacity = '0';
    _shown = incoming;
    _incoming = shown;
    _shownUrl = url;
    _incomingUrl = null;
    _incoming!.style.opacity = '0';
    if (failedUrl.value != null) {
      failedUrl.value = null;
    }
  }

  static void _layout(web.HTMLImageElement image, _BackgroundFrame frame) {
    final bleed = (frame.scale * 100).toStringAsFixed(2);
    final shift = ((1 - frame.scale) * 50).toStringAsFixed(2);
    image.style
      ..width = '$bleed%'
      ..height = '$bleed%'
      ..left = '$shift%'
      ..top = '$shift%'
      ..filter = 'blur(${frame.blurSigma}px)';
  }

  static void _apply() {
    final shown = _shown;
    final incoming = _incoming;
    final frame = _frame;
    if (shown == null || incoming == null || frame == null) return;

    _layout(shown, frame);
    _layout(incoming, frame);

    final url = frame.url;
    if (url == null || url.isEmpty) {
      _incomingUrl = null;
      _shownUrl = null;
      shown.style.opacity = '0';
      incoming.style.opacity = '0';
      shown.removeAttribute('src');
      incoming.removeAttribute('src');
      return;
    }

    if (_shownUrl == url) {
      _incomingUrl = null;
      incoming.style.opacity = '0';
      return;
    }
    if (_incomingUrl == url) return;

    _incomingUrl = url;
    incoming.style.opacity = '0';
    incoming.src = url;
    if (incoming.complete && incoming.naturalWidth > 0) {
      _commitIncoming();
    }
  }

  /// The background photo is a platform view the size of the window. Its slot
  /// sits above the canvas and becomes the browser's hit target, so the cursor
  /// sticks instead of turning into a hand or an I-beam. The photo itself
  /// never needs clicks.
  static void passPointersThrough() => _passPointersThrough();

  static void _passPointersThrough() {
    final background = web.document.querySelector('.ddt-login-background');
    final platformView = background?.parentElement;
    if (platformView == null) return;
    (platformView as web.HTMLElement).style.pointerEvents = 'none';
    final slotName = platformView.getAttribute('slot');
    if (slotName == null || slotName.isEmpty) return;
    final slot = web.document
        .querySelector('flutter-view')
        ?.shadowRoot
        ?.querySelector('slot[name="$slotName"]');
    final slotHost = slot?.parentElement;
    if (slotHost == null) return;
    (slotHost as web.HTMLElement).style.pointerEvents = 'none';
  }
}

class _BackgroundFrame {
  const _BackgroundFrame({
    required this.url,
    required this.blurSigma,
    required this.scale,
  });

  final String? url;
  final double blurSigma;
  final double scale;
}

class WebBackgroundSurface extends StatelessWidget {
  const WebBackgroundSurface({super.key});

  @override
  Widget build(BuildContext context) {
    LoginBackgroundHost.ensureRegistered();
    return IgnorePointer(
      child: HtmlElementView(
        viewType: LoginBackgroundHost.viewType,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
    );
  }
}
