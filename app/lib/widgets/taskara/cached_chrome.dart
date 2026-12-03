import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';


/// Paints [CachedChrome.paintChrome] once into a texture and draws that
/// texture instead of the shapes, as long as the box keeps its size.
///
/// Static decoration (a gradient, a blurred shadow, a hairline border) costs
/// the GPU the same on every frame it is on screen, even when nothing about it
/// changes. A texture costs one textured quad.
///
/// The picture must look the same drawn from the texture as drawn live, so the
/// texture is made at the box's own position within a device pixel: the shape
/// edges fall on the same pixels, and the same coverage, as they would live.
/// While the box moves, which changes that position by a fraction of a pixel
/// every frame, a second texture made at a whole pixel is drawn snapped to the
/// pixel grid instead, and the exact texture is made again once the box has
/// rested for [_settle]. Scrolling therefore never pays for a new texture, and
/// a box at rest is pixel for pixel what the live shapes would give.
///
/// With a transform that is more than a scale and a shift (a rotation, say) the
/// picture is simply drawn live.
class CachedChrome extends SingleChildRenderObjectWidget {
  const CachedChrome({
    super.key,
    required this.recipe,
    required this.paintChrome,
    this.margin = 0,
    this.foreground = false,
    super.child,
  });

  /// Everything, besides the box's size, that changes what [paintChrome]
  /// draws. The texture is made again when it is not equal to the last one.
  final Object recipe;

  /// Draws the picture with the box's top left at the origin, in logical
  /// pixels. It must draw the same for an equal [recipe] and size.
  final void Function(Canvas canvas, Size size) paintChrome;

  /// How far, in logical pixels, the picture reaches beyond the box.
  final double margin;

  /// Whether the picture is drawn over the child instead of under it.
  final bool foreground;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderCachedChrome(
      recipe: recipe,
      paintChrome: paintChrome,
      margin: margin,
      foreground: foreground,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderCachedChrome)
      ..recipe = recipe
      ..paintChrome = paintChrome
      ..margin = margin
      ..foreground = foreground
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

/// How long the box has to rest before its exact texture is made again.
const Duration _settle = Duration(milliseconds: 100);

/// Two phases closer than this, in device pixels, draw alike.
const double _samePhase = 1 / 64;

class _RenderCachedChrome extends RenderProxyBox {
  _RenderCachedChrome({
    required Object recipe,
    required this.paintChrome,
    required double margin,
    required bool foreground,
    required double devicePixelRatio,
  })  : _recipe = recipe,
        _margin = margin,
        _foreground = foreground,
        _devicePixelRatio = devicePixelRatio;

  void Function(Canvas canvas, Size size) paintChrome;

  Object _recipe;
  set recipe(Object value) {
    if (_recipe == value) return;
    _recipe = value;
    _dropImages();
    markNeedsPaint();
  }

  double _margin;
  set margin(double value) {
    if (_margin == value) return;
    _margin = value;
    _dropImages();
    markNeedsPaint();
  }

  bool _foreground;
  set foreground(bool value) {
    if (_foreground == value) return;
    _foreground = value;
    markNeedsPaint();
  }

  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) return;
    _devicePixelRatio = value;
    _dropImages();
    markNeedsPaint();
  }

  /// The texture made at [_exactPhase], and the one made at a whole pixel.
  ui.Image? _exact;
  ui.Image? _snapped;
  Offset _exactPhase = Offset.zero;
  Size? _imageSize;
  Timer? _settleTimer;
  Offset _latestPhase = Offset.zero;

  void _dropImages() {
    _settleTimer?.cancel();
    _settleTimer = null;
    _exact?.dispose();
    _snapped?.dispose();
    _exact = null;
    _snapped = null;
    _imageSize = null;
  }

  @override
  void detach() {
    _dropImages();
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_foreground) _paintChrome(context.canvas, offset);
    super.paint(context, offset);
    if (_foreground) _paintChrome(context.canvas, offset);
  }

  /// The box's top left in device pixels, or null when the box is not drawn
  /// with just a shift: no scale, rotation or skew between it and the view.
  Offset? _devicePosition() {
    // The matrix is in logical pixels; the view's own scale by the device
    // pixel ratio is applied when the layers are drawn.
    final m = getTransformTo(null).storage;
    const eps = 1e-4;
    if ((m[0] - 1).abs() > eps ||
        (m[5] - 1).abs() > eps ||
        m[1].abs() > eps ||
        m[4].abs() > eps ||
        m[3].abs() > eps ||
        m[7].abs() > eps ||
        (m[15] - 1).abs() > eps) {
      return null;
    }
    return Offset(m[12], m[13]) * _devicePixelRatio;
  }

  void _paintChrome(Canvas canvas, Offset offset) {
    if (size.isEmpty) return;
    final device = _devicePosition();
    if (device == null) {
      canvas
        ..save()
        ..translate(offset.dx, offset.dy);
      paintChrome(canvas, size);
      canvas.restore();
      return;
    }

    if (_imageSize != size) {
      _dropImages();
      _imageSize = size;
    }

    final whole = Offset(device.dx.floorToDouble(), device.dy.floorToDouble());
    final phase = device - whole;
    _latestPhase = phase;

    // The first texture is made where the box is now: at rest that is the
    // only one that is ever needed.
    if (_exact == null) {
      _exactPhase = phase;
      _exact = _render(phase);
    }

    final ui.Image image;
    final Offset origin;
    if (_sameAs(phase, _exactPhase)) {
      image = _exact!;
      origin = whole;
      _settleTimer?.cancel();
      _settleTimer = null;
    } else {
      image = _snapped ??= _render(Offset.zero);
      origin = Offset(device.dx.roundToDouble(), device.dy.roundToDouble());
      _settleTimer?.cancel();
      _settleTimer = Timer(_settle, _remakeExact);
    }

    final reach = _reachPixels;
    final destination = offset + (origin - device) / _devicePixelRatio;
    canvas
      ..save()
      ..translate(destination.dx, destination.dy)
      ..scale(1 / _devicePixelRatio)
      ..drawImage(
        image,
        Offset(-reach, -reach),
        Paint()..filterQuality = FilterQuality.none,
      )
      ..restore();
  }

  bool _sameAs(Offset a, Offset b) =>
      (a.dx - b.dx).abs() < _samePhase && (a.dy - b.dy).abs() < _samePhase;

  void _remakeExact() {
    _settleTimer = null;
    if (!attached) return;
    _exact?.dispose();
    _exactPhase = _latestPhase;
    _exact = _render(_exactPhase);
    markNeedsPaint();
  }

  /// The margin, whole device pixels with one to spare.
  double get _reachPixels => (_margin * _devicePixelRatio).ceilToDouble() + 1;

  /// The picture at [phase] device pixels into its first pixel.
  ui.Image _render(Offset phase) {
    final reach = _reachPixels;
    final width =
        (size.width * _devicePixelRatio + phase.dx).ceil() + 2 * reach.toInt();
    final height =
        (size.height * _devicePixelRatio + phase.dy).ceil() + 2 * reach.toInt();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(reach + phase.dx, reach + phase.dy)
      ..scale(_devicePixelRatio);
    paintChrome(canvas, size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }
}
