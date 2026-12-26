import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class OcrExpenseException implements Exception {
  final String message;

  OcrExpenseException(this.message);

  @override
  String toString() => message;
}

class OcrExpenseService {
  final ImagePicker _picker;
  final TextRecognizer _recognizer;

  OcrExpenseService()
      : _picker = ImagePicker(),
        _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  Future<String?> scanReceipt({required bool fromCamera}) async {
    final XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 92,
      );
    } catch (_) {
      throw OcrExpenseException(
        'Camera or gallery permission was denied. Enable it in Settings and try again.',
      );
    }

    if (picked == null) return null;

    try {
      final inputImage = InputImage.fromFile(File(picked.path));
      final recognized = await _recognizer.processImage(inputImage);
      return recognized.text.trim();
    } catch (_) {
      throw OcrExpenseException(
        'The receipt could not be read. Try better lighting or a steadier shot.',
      );
    }
  }

  void dispose() => _recognizer.close();
}
