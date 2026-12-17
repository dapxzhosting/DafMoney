import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../transactions/data/receipt_repository.dart';

Future<Uint8List?> showPhotoCropper(BuildContext context, Uint8List source) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _CropPage(source: source),
    ),
  );
}

class _CropPage extends StatefulWidget {
  const _CropPage({required this.source});

  final Uint8List source;

  @override
  State<_CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<_CropPage> {
  final _boundary = GlobalKey();
  final _controller = TransformationController();
  ui.Image? _image;
  bool _busy = false;
  bool _circle = true;

  @override
  void initState() {
    super.initState();
    ui.decodeImageFromList(widget.source, (image) {
      if (mounted) setState(() => _image = image);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _image?.dispose();
    super.dispose();
  }

  Size _childSize(double view) {
    final w = _image!.width.toDouble();
    final h = _image!.height.toDouble();
    return w >= h ? Size(view * w / h, view) : Size(view, view * h / w);
  }

  void _center(double view) {
    final c = _childSize(view);
    _controller.value = Matrix4.translationValues(
      -(c.width - view) / 2,
      -(c.height - view) / 2,
      0,
    );
  }

  Future<void> _done(double view) async {
    setState(() => _busy = true);
    try {
      final boundary =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      for (final target in const [512.0, 384.0, 256.0]) {
        final image = await boundary.toImage(pixelRatio: target / view);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final bytes = data!.buffer.asUint8List();
        if (bytes.length <= ReceiptRepository.maxBytes) {
          if (mounted) Navigator.pop(context, bytes);
          return;
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto terlalu besar. Pilih foto lain.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Gagal memotong foto.')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final view = (width - 32).clamp(240.0, 420.0);
    final image = _image;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Sesuaikan foto'),
        actions: [
          IconButton(
            tooltip: _circle ? 'Bingkai bulat' : 'Bingkai persegi',
            onPressed: () => setState(() => _circle = !_circle),
            icon: Icon(
              _circle ? Icons.circle_outlined : Icons.crop_square_rounded,
            ),
          ),
        ],
      ),
      body: image == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: Center(
                    child: SizedBox(
                      width: view,
                      height: view,
                      child: Stack(
                        children: [
                          RepaintBoundary(
                            key: _boundary,
                            child: ClipRect(
                              child: InteractiveViewer(
                                transformationController: _controller,
                                constrained: false,
                                minScale: 1,
                                maxScale: 6,
                                boundaryMargin: EdgeInsets.zero,
                                onInteractionStart: (_) {},
                                child: Builder(
                                  builder: (context) {
                                    final c = _childSize(view);
                                    if (_controller.value.isIdentity()) {
                                      WidgetsBinding.instance
                                          .addPostFrameCallback(
                                            (_) => _center(view),
                                          );
                                    }
                                    return Image.memory(
                                      widget.source,
                                      width: c.width,
                                      height: c.height,
                                      fit: BoxFit.fill,
                                      gaplessPlayback: true,
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                          IgnorePointer(
                            child: CustomPaint(
                              size: Size(view, view),
                              painter: _MaskPainter(circle: _circle),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Geser dan cubit untuk mengepaskan foto',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Colors.white70),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                            ),
                            onPressed: _busy ? null : () => _center(view),
                            child: const Text('Atur ulang'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _busy ? null : () => _done(view),
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Gunakan foto'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MaskPainter extends CustomPainter {
  const _MaskPainter({required this.circle});

  final bool circle;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final hole = Path()..addOval(Rect.fromLTWH(0, 0, size.width, size.height));
    final dim = circle
        ? Path.combine(PathOperation.difference, full, hole)
        : Path();
    canvas.drawPath(dim, Paint()..color = Colors.black.withValues(alpha: 0.55));
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (circle) {
      canvas.drawOval(Offset.zero & size, line);
    } else {
      canvas.drawRect(Offset.zero & size, line);
    }
  }

  @override
  bool shouldRepaint(covariant _MaskPainter oldDelegate) =>
      oldDelegate.circle != circle;
}
