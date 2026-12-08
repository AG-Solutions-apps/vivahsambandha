import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';

class SquareImageCropScreen extends StatefulWidget {
  final File imageFile;
  final String title;

  const SquareImageCropScreen({
    super.key,
    required this.imageFile,
    this.title = 'Crop Photo (Square)',
  });

  @override
  State<SquareImageCropScreen> createState() => _SquareImageCropScreenState();
}

class _SquareImageCropScreenState extends State<SquareImageCropScreen> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformController = TransformationController();

  double? _rawWidth;
  double? _rawHeight;
  double _lastCropSize = 0;
  int _quarterTurns = 0;
  double _currentScale = 1.0;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadImageDimensions();
    _transformController.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() > 0.01 && mounted) {
      setState(() {
        _currentScale = scale.clamp(0.5, 4.5);
      });
    }
  }

  Future<void> _loadImageDimensions() async {
    try {
      final bytes = await widget.imageFile.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _rawWidth = frame.image.width.toDouble();
          _rawHeight = frame.image.height.toDouble();
        });
      }
      frame.image.dispose();
      codec.dispose();
    } catch (e) {
      debugPrint("Error loading image dimensions for cropper: $e");
      if (mounted) {
        setState(() {
          _rawWidth = 1000;
          _rawHeight = 1000;
        });
      }
    }
  }

  void _centerImageForCropSize(double cropSize) {
    if (_rawWidth == null || _rawHeight == null || cropSize <= 0) return;
    final dims = _computeDisplayDimensions(cropSize);
    final dx = (cropSize - dims.width) / 2.0;
    final dy = (cropSize - dims.height) / 2.0;
    _transformController.value = Matrix4.identity()..translateByDouble(dx, dy, 0.0, 1.0);
    _currentScale = 1.0;
  }

  Size _computeDisplayDimensions(double cropSize) {
    final rawW = _rawWidth ?? cropSize;
    final rawH = _rawHeight ?? cropSize;
    final effW = (_quarterTurns % 2 == 0) ? rawW : rawH;
    final effH = (_quarterTurns % 2 == 0) ? rawH : rawW;

    if (effW <= 0 || effH <= 0) return Size(cropSize, cropSize);

    // Fit shorter side to fill the square crop box cleanly
    if (effW < effH) {
      return Size(cropSize, cropSize * (effH / effW));
    } else {
      return Size(cropSize * (effW / effH), cropSize);
    }
  }

  void _rotate90(double cropSize) {
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
      _centerImageForCropSize(cropSize);
    });
  }

  void _setZoomScale(double newScale, double cropSize) {
    final oldMatrix = _transformController.value.clone();
    final oldScale = oldMatrix.getMaxScaleOnAxis();
    if (oldScale <= 0) return;

    final ratio = newScale / oldScale;
    final focal = Offset(cropSize / 2.0, cropSize / 2.0);

    final nextMatrix = Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0.0, 1.0)
      ..scaleByDouble(ratio, ratio, 1.0, 1.0)
      ..translateByDouble(-focal.dx, -focal.dy, 0.0, 1.0)
      ..multiply(oldMatrix);

    _transformController.value = nextMatrix;
    setState(() {
      _currentScale = newScale;
    });
  }

  Future<void> _cropAndSave(double cropSize) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      await Future.delayed(const Duration(milliseconds: 30));
      final boundary = _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.pop(context, widget.imageFile);
        return;
      }

      // Render crisp 960x960 square output
      final double pixelRatio = (960.0 / cropSize).clamp(2.0, 4.0);
      final ui.Image croppedUiImage = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await croppedUiImage.toByteData(format: ui.ImageByteFormat.png);
      croppedUiImage.dispose();

      if (byteData == null) {
        if (mounted) Navigator.pop(context, widget.imageFile);
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final outFile = File(
        '${tempDir.path}${Platform.pathSeparator}cropped_sq_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await outFile.writeAsBytes(byteData.buffer.asUint8List());

      if (mounted) {
        Navigator.pop(context, outFile);
      }
    } catch (e) {
      debugPrint("❌ Error cropping square image: $e");
      if (mounted) {
        setState(() => _isSaving = false);
        Navigator.pop(context, widget.imageFile);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final screenH = MediaQuery.of(context).size.height;
    final double cropSize = (screenW - 40).clamp(220.0, screenH * 0.55);

    if (_rawWidth != null && (_lastCropSize - cropSize).abs() > 1.0) {
      _lastCropSize = cropSize;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _centerImageForCropSize(cropSize));
        }
      });
    }

    final displayDims = _computeDisplayDimensions(cropSize);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _isSaving ? null : () => Navigator.pop(context, null),
        ),
        actions: [
          TextButton.icon(
            onPressed: _isSaving ? null : () => _rotate90(cropSize),
            icon: const Icon(Icons.rotate_right_rounded, color: Colors.white, size: 20),
            label: const Text('Rotate', style: TextStyle(color: Colors.white, fontSize: 13)),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                'Pinch, zoom, or drag the photo inside the square frame',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ),

            const Spacer(),

            // Square 1:1 Cropper Frame
            Center(
              child: _rawWidth == null
                  ? SizedBox(
                      width: cropSize,
                      height: cropSize,
                      child: const Center(
                        child: CircularProgressIndicator(color: AppColors.primary),
                      ),
                    )
                  : SizedBox(
                      width: cropSize,
                      height: cropSize,
                      child: Stack(
                        children: [
                          // Captured RepaintBoundary (1:1 Square without grid overlay)
                          RepaintBoundary(
                            key: _cropKey,
                            child: Container(
                              width: cropSize,
                              height: cropSize,
                              color: Colors.black,
                              child: ClipRect(
                                child: InteractiveViewer(
                                  transformationController: _transformController,
                                  constrained: false,
                                  minScale: 0.5,
                                  maxScale: 4.5,
                                  boundaryMargin: EdgeInsets.all(cropSize * 0.65),
                                  child: SizedBox(
                                    width: displayDims.width,
                                    height: displayDims.height,
                                    child: RotatedBox(
                                      quarterTurns: _quarterTurns,
                                      child: Image.file(
                                        widget.imageFile,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Square Rule-of-Thirds Grid & Border Overlay
                          IgnorePointer(
                            child: Container(
                              width: cropSize,
                              height: cropSize,
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: CustomPaint(
                                painter: _SquareGridPainter(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),

            const Spacer(),

            // Zoom Slider & Reset Controls
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  const Icon(Icons.zoom_out_rounded, color: Colors.white70, size: 20),
                  Expanded(
                    child: Slider(
                      value: _currentScale.clamp(0.5, 4.5),
                      min: 0.5,
                      max: 4.5,
                      activeColor: const Color(0xFFE91E63),
                      inactiveColor: Colors.white24,
                      onChanged: _isSaving ? null : (val) => _setZoomScale(val, cropSize),
                    ),
                  ),
                  const Icon(Icons.zoom_in_rounded, color: Colors.white70, size: 20),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _isSaving
                        ? null
                        : () => setState(() {
                              _quarterTurns = 0;
                              _centerImageForCropSize(cropSize);
                            }),
                    child: const Text(
                      'Reset',
                      style: TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Bottom Action Buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving ? null : () => Navigator.pop(context, widget.imageFile),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white38),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Use Original'),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving || _rawWidth == null
                          ? null
                          : () => _cropAndSave(cropSize),
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.crop_rounded, size: 20),
                      label: Text(
                        _isSaving ? 'Cropping...' : 'Crop & Save Square',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SquareGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1;

    final thirdW = size.width / 3;
    final thirdH = size.height / 3;

    // Vertical lines
    canvas.drawLine(Offset(thirdW, 0), Offset(thirdW, size.height), paint);
    canvas.drawLine(Offset(thirdW * 2, 0), Offset(thirdW * 2, size.height), paint);

    // Horizontal lines
    canvas.drawLine(Offset(0, thirdH), Offset(size.width, thirdH), paint);
    canvas.drawLine(Offset(0, thirdH * 2), Offset(size.width, thirdH * 2), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
