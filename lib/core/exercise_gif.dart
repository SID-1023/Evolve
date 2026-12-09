import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

const int _maxAutomaticGifRetries = 3;
const Duration _gifLoadTimeout = Duration(seconds: 20);

bool isRetryableGifError(Object error) {
  if (error is NetworkImageLoadException) {
    return error.statusCode == 408 ||
        error.statusCode == 429 ||
        error.statusCode >= 500;
  }

  final message = '$error'.toLowerCase();
  return message.contains('timeout') ||
      message.contains('socketexception') ||
      message.contains('httpexception') ||
      message.contains('connection reset') ||
      message.contains('connection closed') ||
      message.contains('failed host lookup') ||
      message.contains('network is unreachable');
}

Duration exerciseGifRetryDelay(int retry) =>
    Duration(milliseconds: 800 * (1 << (retry - 1)));

class ExerciseGifImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;
  final String? semanticLabel;
  final ImageProvider<Object>? imageProvider;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext context, VoidCallback retry)? errorBuilder;

  const ExerciseGifImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.cacheWidth,
    this.semanticLabel,
    this.imageProvider,
    this.loadingBuilder,
    this.errorBuilder,
  });

  @override
  State<ExerciseGifImage> createState() => _ExerciseGifImageState();
}

class _ExerciseGifImageState extends State<ExerciseGifImage> {
  Timer? _retryTimer;
  Timer? _loadTimer;
  ImageProvider<Object>? _provider;
  int _automaticRetries = 0;
  int _attempt = 0;
  bool _retrying = false;
  bool _failed = false;
  bool _failureUpdateQueued = false;

  @override
  void initState() {
    super.initState();
    _armLoadTimeout();
  }

  @override
  void didUpdateWidget(covariant ExerciseGifImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _retryTimer?.cancel();
      _loadTimer?.cancel();
      _automaticRetries = 0;
      _attempt = 0;
      _retrying = false;
      _failed = false;
      _armLoadTimeout();
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _loadTimer?.cancel();
    super.dispose();
  }

  void _armLoadTimeout() {
    _loadTimer?.cancel();
    if (widget.url.trim().isEmpty) return;
    _loadTimer = Timer(_gifLoadTimeout, () {
      if (!mounted || _failed || _retrying) return;
      _onError(
        TimeoutException('GIF image request timed out', _gifLoadTimeout),
        StackTrace.current,
      );
    });
  }

  ImageProvider<Object> _imageProvider(BuildContext context) {
    final suppliedProvider = widget.imageProvider;
    if (suppliedProvider != null) return suppliedProvider;

    final explicitWidth = widget.cacheWidth;
    final logicalWidth = widget.width;
    final width = explicitWidth ??
        (logicalWidth != null && logicalWidth.isFinite
            ? (logicalWidth * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(1, 2048)
            : null);
    final ImageProvider<Object> provider = NetworkImage(widget.url);
    return width == null ? provider : ResizeImage(provider, width: width);
  }

  void _onError(Object error, StackTrace? stackTrace) {
    _loadTimer?.cancel();
    final status = error is NetworkImageLoadException
        ? 'HTTP ${error.statusCode}'
        : error.runtimeType.toString();
    debugPrint(
      'EVOLVE GIF failed: ${widget.url} | $status | $error '
      '(attempt ${_automaticRetries + 1})',
    );

    if (isRetryableGifError(error) &&
        _automaticRetries < _maxAutomaticGifRetries &&
        !_retrying) {
      _retrying = true;
      final retry = ++_automaticRetries;
      final delay = exerciseGifRetryDelay(retry);
      debugPrint(
        'EVOLVE GIF retry scheduled: ${widget.url} '
        'in ${delay.inMilliseconds}ms ($retry/$_maxAutomaticGifRetries)',
      );
      _retryTimer?.cancel();
      _retryTimer = Timer(delay, () => _retry(automatic: true));
      return;
    }

    _failed = true;
    if (!mounted || _failureUpdateQueued) return;

    _failureUpdateQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _failureUpdateQueued = false);
    });
  }

  Future<void> _retry({bool automatic = false}) async {
    if (_retrying && !automatic) return;
    _retryTimer?.cancel();

    setState(() {
      _retrying = true;
      _failed = false;
    });
    await WidgetsBinding.instance.endOfFrame;

    final provider = _provider;
    if (provider != null) {
      await provider.evict();
    }
    if (!mounted) return;

    _armLoadTimeout();
    setState(() {
      _retrying = false;
      _attempt++;
      if (!automatic) _automaticRetries = 0;
    });
  }

  Widget _loading(BuildContext context) {
    return widget.loadingBuilder?.call(context) ??
        Container(
          color: C.surface,
          alignment: Alignment.center,
          child: const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: C.crimson,
            ),
          ),
        );
  }

  Widget _error(BuildContext context) {
    return widget.errorBuilder?.call(context, () => _retry()) ??
        Container(
          color: C.surface,
          alignment: Alignment.center,
          child: InkWell(
            onTap: () => _retry(),
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_not_supported_outlined, color: C.muted),
                  SizedBox(height: 4),
                  Text(
                    'GIF failed to load · Retry',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: C.muted, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.url.trim().isEmpty) return _error(context);
    if (_failed) return _error(context);
    if (_retrying) return _loading(context);

    final provider = _imageProvider(context);
    _provider = provider;

    return Image(
      key: ValueKey('${widget.url}-$_attempt'),
      image: provider,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      semanticLabel: widget.semanticLabel,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) {
          _loadTimer?.cancel();
          return child;
        }
        return _loading(context);
      },
      errorBuilder: (context, error, stackTrace) {
        _onError(error, stackTrace);
        return _loading(context);
      },
    );
  }
}
