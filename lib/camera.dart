import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// شاشة تصوير مثل واتساب: زر التقاط في المنتصف وزر المعرض بالأسفل.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, this.title = 'صورة قبل الصيانة'});
  final String title;
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? camera;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    open();
  }

  Future<void> open() async {
    try {
      final all = await availableCameras();
      final back = all.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => all.first);
      final c = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await c.initialize();
      if (!mounted) return c.dispose();
      setState(() => camera = c);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر فتح الكاميرا، اختر صورة من الملفات');
    }
  }

  @override
  void dispose() {
    camera?.dispose();
    super.dispose();
  }

  Future<void> pick(Future<XFile?> Function() source) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final photo = await source();
      if (photo != null && mounted) return Navigator.pop(context, photo);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر الحصول على الصورة')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, leading: const CloseButton(), title: Text(widget.title)),
        body: SafeArea(
          child: Column(children: [
            Expanded(child: Center(child: camera != null
                ? CameraPreview(camera!)
                : error != null ? Text(error!) : const CircularProgressIndicator())),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                IconButton.filledTonal(
                    iconSize: 30,
                    tooltip: 'من الملفات',
                    onPressed: () => pick(() => ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80)),
                    icon: const Icon(Icons.photo_library)),
                Expanded(child: Center(child: IconButton(
                    iconSize: 76,
                    onPressed: camera == null ? null : () => pick(camera!.takePicture),
                    icon: const Icon(Icons.radio_button_checked)))),
                const SizedBox(width: 48),
              ]),
            ),
          ]),
        ),
      );
}
