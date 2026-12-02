import 'dart:async';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../config/login_background_config.dart';
import '../theme/ddt_theme.dart';
import 'login_background_host.dart';

class LoginBackground extends StatefulWidget {
  const LoginBackground({super.key, this.appBackdrop = false});

  /// Сильно размытый и затонированный фон всего приложения.
  /// На экране входа остаётся лёгкая обработка того же кадра.
  final bool appBackdrop;

  @override
  State<LoginBackground> createState() => _LoginBackgroundState();
}

class _LoginBackgroundState extends State<LoginBackground> {
  static String? _sharedLightNetworkUrl;
  static String? _sharedDarkNetworkUrl;
  static bool _sharedUrlsReady = false;

  late final String? _lightNetworkUrl;
  late final String? _darkNetworkUrl;

  @override
  void initState() {
    super.initState();
    _ensureSharedUrls();
    _lightNetworkUrl = _sharedLightNetworkUrl;
    _darkNetworkUrl = _sharedDarkNetworkUrl;
  }

  static void _ensureSharedUrls() {
    if (_sharedUrlsReady) return;
    _sharedUrlsReady = true;
    _sharedLightNetworkUrl = LoginBackgroundConfig.pickRandomNetworkUrl(
      isDark: false,
    );
    _sharedDarkNetworkUrl = LoginBackgroundConfig.pickRandomNetworkUrl(
      isDark: true,
    );
    final light = _sharedLightNetworkUrl;
    final dark = _sharedDarkNetworkUrl;
    if (light != null) LoginBackgroundHost.preload(light);
    if (dark != null) LoginBackgroundHost.preload(dark);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LoginBackgroundHost.failedUrl,
      builder: (context, _) => _buildBackground(context),
    );
  }

  Widget _buildBackground(BuildContext context) {
    final assetPath = LoginBackgroundConfig.assetPath;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final networkUrl = isDark ? _darkNetworkUrl : _lightNetworkUrl;
    final failed = LoginBackgroundHost.failedUrl.value == networkUrl;
    final sigma = widget.appBackdrop
        ? (isDark
              ? LoginBackgroundConfig.appBackdropBlurSigma
              : LoginBackgroundConfig.appBackdropLightBlurSigma)
        : LoginBackgroundConfig.backgroundBlurSigma;
    final scale = widget.appBackdrop ? 1.22 : 1.06;

    LoginBackgroundHost.sync(
      url: failed ? null : networkUrl,
      blurSigma: sigma,
      scale: scale,
    );

    final showWebPhoto = kIsWeb && networkUrl != null && !failed;
    final showFlutterPhoto = !showWebPhoto;
    final photo = !showFlutterPhoto
        ? const SizedBox.expand()
        : networkUrl != null && !failed
        ? _NetworkBackgroundImage(url: networkUrl)
        : assetPath.isNotEmpty
        ? _AssetBackgroundImage(path: assetPath)
        : _GradientFallback(isDark: isDark);

    final overlay = widget.appBackdrop
        ? (isDark ? DdtTheme.darkBackground : DdtTheme.lightBackground)
              .withValues(
                alpha: isDark
                    ? LoginBackgroundConfig.appBackdropDarkOverlayOpacity
                    : LoginBackgroundConfig.appBackdropLightOverlayOpacity,
              )
        : (isDark ? Colors.black : Colors.white).withValues(
            alpha: isDark
                ? LoginBackgroundConfig.darkOverlayOpacity
                : LoginBackgroundConfig.lightOverlayOpacity,
          );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (showWebPhoto) const WebBackgroundSurface(),
        if (showFlutterPhoto)
          _SettledBlur(
            sigma: sigma,
            scale: scale,
            provider: _photoProvider(
              networkUrl: networkUrl,
              failed: failed,
              assetPath: assetPath,
            ),
            child: photo,
          ),
        ColoredBox(color: overlay),
      ],
    );
  }
}

ImageProvider? _photoProvider({
  required String? networkUrl,
  required bool failed,
  required String assetPath,
}) {
  if (networkUrl != null && !failed) return NetworkImage(networkUrl);
  if (assetPath.isNotEmpty) return AssetImage(assetPath);
  return null;
}

/// Размытие фона статичное. После первого кадра оно хранится картинкой,
/// чтобы анимации не прогоняли фильтр по всему окну заново.
class _SettledBlur extends StatefulWidget {
  const _SettledBlur({
    required this.sigma,
    required this.scale,
    required this.provider,
    required this.child,
  });

  final double sigma;
  final double scale;
  final ImageProvider? provider;
  final Widget child;

  @override
  State<_SettledBlur> createState() => _SettledBlurState();
}

class _SettledBlurState extends State<_SettledBlur> {
  final GlobalKey _boundaryKey = GlobalKey();
  ui.Image? _frozen;
  Size? _frozenSize;
  double? _frozenDpr;
  double? _frozenSigma;
  double? _frozenScale;
  ImageProvider? _boundProvider;
  ImageStream? _stream;
  late final ImageStreamListener _imageListener = ImageStreamListener(
    _onImage,
    onError: _onImageError,
  );
  ImageInfo? _keptFrame;
  bool _sourceReady = false;
  bool _capturing = false;
  bool _captureQueued = false;
  Timer? _debounce;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _sourceReady = widget.provider == null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bind(widget.provider);
  }

  @override
  void didUpdateWidget(_SettledBlur oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider == widget.provider) return;
    _sourceReady = widget.provider == null;
    _keptFrame?.dispose();
    _keptFrame = null;
    _debounce?.cancel();
    _captureQueued = false;
    _capturing = false;
    _releaseFrozen();
    _bind(widget.provider);
  }

  void _bind(ImageProvider? provider) {
    if (provider == _boundProvider && _stream != null) return;
    if (provider == null && _boundProvider == null) return;
    _stream?.removeListener(_imageListener);
    _stream = null;
    _boundProvider = provider;
    if (provider == null) return;
    _stream = provider.resolve(createLocalImageConfiguration(context));
    _stream!.addListener(_imageListener);
  }

  void _onImage(ImageInfo info, bool synchronousCall) {
    final previous = _keptFrame;
    _keptFrame = info;
    previous?.dispose();
    if (_sourceReady) return;
    _sourceReady = true;
    _requestCapture(urgent: true);
  }

  void _onImageError(Object error, StackTrace? stackTrace) {
    if (_sourceReady) return;
    _sourceReady = true;
    _requestCapture(urgent: true);
  }

  bool _matches(Size size, double dpr) {
    return _frozen != null &&
        _frozenSize == size &&
        _frozenDpr == dpr &&
        _frozenSigma == widget.sigma &&
        _frozenScale == widget.scale;
  }

  bool get _urgent {
    return _frozen == null ||
        _frozenSigma != widget.sigma ||
        _frozenScale != widget.scale;
  }

  void _requestCapture({required bool urgent}) {
    if (!mounted || !_sourceReady || _capturing) return;
    _captureQueued = true;
    _debounce?.cancel();
    _debounce = Timer(
      urgent ? Duration.zero : const Duration(milliseconds: 160),
      () {
        if (!mounted || !_sourceReady || _capturing) return;
        setState(() => _capturing = true);
        WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
      },
    );
  }

  Future<void> _capture() async {
    final token = ++_token;
    final boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (!mounted ||
        boundary == null ||
        !boundary.hasSize ||
        boundary.size.isEmpty) {
      if (mounted) {
        setState(() {
          _capturing = false;
          _captureQueued = false;
        });
      }
      return;
    }
    if (boundary.debugNeedsPaint) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
      return;
    }
    try {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final image = await boundary.toImage(pixelRatio: dpr);
      if (!mounted || token != _token) {
        image.dispose();
        return;
      }
      final previous = _frozen;
      setState(() {
        _frozen = image;
        _frozenSize = boundary.size;
        _frozenDpr = dpr;
        _frozenSigma = widget.sigma;
        _frozenScale = widget.scale;
        _capturing = false;
        _captureQueued = false;
      });
      previous?.dispose();
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() {
        _capturing = false;
        _captureQueued = false;
      });
    }
  }

  void _releaseFrozen() {
    _token++;
    _frozen?.dispose();
    _frozen = null;
    _frozenSize = null;
    _frozenDpr = null;
    _frozenSigma = null;
    _frozenScale = null;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _stream?.removeListener(_imageListener);
    _keptFrame?.dispose();
    _frozen?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final ready = _matches(size, dpr) && !_capturing;
        final showLive = !ready && (_frozen == null || _capturing || _urgent);
        if (!ready && !_capturing && !_captureQueued && _sourceReady && size.isFinite) {
          _captureQueued = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _requestCapture(urgent: _urgent);
          });
        }
        if (!showLive && _frozen != null) {
          return RepaintBoundary(
            child: RawImage(
              image: _frozen,
              width: size.width,
              height: size.height,
              fit: BoxFit.fill,
              filterQuality: ready ? FilterQuality.none : FilterQuality.low,
            ),
          );
        }
        return RepaintBoundary(
          key: _boundaryKey,
          child: _BlurredBackground(
            sigma: widget.sigma,
            scale: widget.scale,
            child: widget.child,
          ),
        );
      },
    );
  }
}

class _BlurredBackground extends StatelessWidget {
  const _BlurredBackground({
    required this.child,
    required this.sigma,
    required this.scale,
  });

  final Widget child;
  final double sigma;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Transform.scale(
        scale: scale,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.clamp,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _NetworkBackgroundImage extends StatelessWidget {
  const _NetworkBackgroundImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return _GradientFallback(isDark: isDark);
      },
    );
  }
}

class _AssetBackgroundImage extends StatelessWidget {
  const _AssetBackgroundImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: AssetImage(path),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return _GradientFallback(isDark: isDark);
      },
    );
  }
}

class _GradientFallback extends StatelessWidget {
  const _GradientFallback({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF07080B), Color(0xFF0F1115), Color(0xFF090A0E)]
              : const [Color(0xFFE6ECF7), Color(0xFFEEF2F7), Color(0xFFE3EBF6)],
        ),
      ),
    );
  }
}
