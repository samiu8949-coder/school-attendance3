import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// First implementation stage:
/// - Opens the Android camera
/// - Captures a still image
/// - Detects every visible face in that image with ML Kit
/// - Draws face boxes for teacher review
///
/// This is face DETECTION only. It does not identify students or mark attendance.
class FaceDetectionScreen extends StatefulWidget {
  const FaceDetectionScreen({super.key});

  @override
  State<FaceDetectionScreen> createState() => _FaceDetectionScreenState();
}

class _FaceDetectionScreenState extends State<FaceDetectionScreen> {
  CameraController? _cameraController;
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      enableLandmarks: false,
      enableContours: false,
      enableClassification: false,
      minFaceSize: 0.04,
    ),
  );

  bool _initializing = true;
  bool _processing = false;
  String? _error;
  String? _capturedPath;
  List<Rect> _faceBoxes = [];
  Size? _capturedImageSize;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw Exception('Is Android device par camera available nahi hai.');
      }

      final preferredCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        preferredCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Camera start nahi ho saka: $e';
        _initializing = false;
      });
    }
  }

  Future<void> _captureAndDetect() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _processing) {
      return;
    }

    setState(() {
      _processing = true;
      _error = null;
    });

    try {
      final photo = await controller.takePicture();
      final inputImage = InputImage.fromFilePath(photo.path);
      final faces = await _faceDetector.processImage(inputImage);

      final bytes = await File(photo.path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final imageSize = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      codec.dispose();

      if (!mounted) return;
      setState(() {
        _capturedPath = photo.path;
        _faceBoxes = faces.map((face) => face.boundingBox).toList();
        _capturedImageSize = imageSize;
        _processing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Face detection mein masla aaya: $e';
        _processing = false;
      });
    }
  }

  Future<void> _retake() async {
    if (!mounted) return;
    setState(() {
      _capturedPath = null;
      _faceBoxes = [];
      _capturedImageSize = null;
      _error = null;
    });
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Face Detection Camera')),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _cameraController == null
              ? _messageView()
              : Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: _capturedPath == null
                            ? _cameraPreview()
                            : _capturedPhoto(),
                      ),
                    ),
                    if (_capturedPath != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Card(
                          child: ListTile(
                            leading: const Icon(Icons.face, color: Colors.green, size: 32),
                            title: Text(
                              '${_faceBoxes.length} face(s) detected',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: const Text(
                              'Yeh sirf chehray detect karta hai, students ki identity nahi.',
                            ),
                          ),
                        ),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(_error!, style: const TextStyle(color: Colors.red)),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      child: Row(
                        children: [
                          if (_capturedPath != null)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _processing ? null : _retake,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retake'),
                              ),
                            ),
                          if (_capturedPath != null) const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _processing
                                  ? null
                                  : _capturedPath == null
                                      ? _captureAndDetect
                                      : _retake,
                              icon: _processing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Icon(_capturedPath == null ? Icons.camera_alt : Icons.camera),
                              label: Text(
                                _processing
                                    ? 'Checking faces...'
                                    : _capturedPath == null
                                        ? 'Capture & Detect'
                                        : 'New Photo',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _messageView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography, size: 52, color: Colors.red),
            const SizedBox(height: 12),
            Text(_error ?? 'Camera unavailable', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _initializing = true;
                  _error = null;
                });
                _initializeCamera();
              },
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cameraPreview() {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: Text('Camera not ready'));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Center(child: CameraPreview(controller)),
    );
  }

  Widget _capturedPhoto() {
    final path = _capturedPath;
    final imageSize = _capturedImageSize;
    if (path == null || imageSize == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SizedBox.expand(
            child: CustomPaint(
              foregroundPainter: _FaceBoxesPainter(
                imageSize: imageSize,
                faceBoxes: _faceBoxes,
              ),
              child: Image.file(
                File(path),
                fit: BoxFit.contain,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FaceBoxesPainter extends CustomPainter {
  final Size imageSize;
  final List<Rect> faceBoxes;

  const _FaceBoxesPainter({
    required this.imageSize,
    required this.faceBoxes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / imageSize.width)
        .clamp(0.0, size.height / imageSize.height).toDouble();
    final renderedWidth = imageSize.width * scale;
    final renderedHeight = imageSize.height * scale;
    final offsetX = (size.width - renderedWidth) / 2;
    final offsetY = (size.height - renderedHeight) / 2;

    final paint = Paint()
      ..color = Colors.greenAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    for (final box in faceBoxes) {
      final mapped = Rect.fromLTRB(
        offsetX + box.left * scale,
        offsetY + box.top * scale,
        offsetX + box.right * scale,
        offsetY + box.bottom * scale,
      );
      canvas.drawRect(mapped, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FaceBoxesPainter oldDelegate) {
    return oldDelegate.imageSize != imageSize ||
        oldDelegate.faceBoxes != faceBoxes;
  }
}
