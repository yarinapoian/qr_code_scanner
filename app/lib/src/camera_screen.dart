import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'background_scan.dart';
import 'image_conversion.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  String _text = 'QR не знайдено';
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _show('Камеру не знайдено');
        return;
      }

      final controller = CameraController(
        _backCamera(cameras),
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      await controller.startImageStream(_onFrame);
      setState(() {
        _controller = controller;
      });
    } on CameraException catch (e) {
      _show('Помилка камери: ${e.description ?? e.code}');
    }
  }

  CameraDescription _backCamera(List<CameraDescription> cameras) {
    for (final c in cameras) {
      if (c.lensDirection == CameraLensDirection.back) return c;
    }
    return cameras.first;
  }

  void _show(String text) {
    if (!mounted) return;
    setState(() {
      _text = text;
    });
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_scanning) return;
    _scanning = true;

    final y = image.planes.first;
    final luminance = luminanceFromYPlane(
      image.width,
      image.height,
      y.bytes,
      y.bytesPerRow,
    );
    final report = await scanInBackground(centreSquare(luminance));

    _scanning = false;
    _show(resultText(report));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR сканер')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(aspectRatio: 1, child: _preview()),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                _text,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: Colors.black);
    }

    final size = controller.value.previewSize!;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}
