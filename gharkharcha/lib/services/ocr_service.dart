import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrResult {
  final String fullText;   
  final double? amount;    
  const OcrResult({required this.fullText, this.amount});
}

class OcrService {
  final _picker     = ImagePicker();
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  Future<OcrResult?> scanBill({bool fromCamera = true}) async {
    final XFile? picked = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 90,
    );

    if (picked == null) return null;

    final inputImage    = InputImage.fromFile(File(picked.path));
    final RecognizedText result = await _recognizer.processImage(inputImage);

    final fullText = result.text.trim();
    if (fullText.isEmpty) return null;

    final amount = _extractAmount(fullText);

    return OcrResult(fullText: fullText, amount: amount);
  }

  double? _extractAmount(String text) {
    final matches = RegExp(r'\d+(\.\d{1,2})?').allMatches(text);
    if (matches.isEmpty) return null;

    final numbers = matches
        .map((m) => double.tryParse(m.group(0)!))
        .whereType<double>()
        .toList();

    return numbers.isNotEmpty ? numbers.reduce((a, b) => a > b ? a : b) : null;
  }

  void dispose() => _recognizer.close();
}
