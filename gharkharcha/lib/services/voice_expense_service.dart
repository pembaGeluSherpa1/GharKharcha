import 'package:speech_to_text/speech_to_text.dart';

class VoiceExpenseException implements Exception {
  final String message;

  VoiceExpenseException(this.message);

  @override
  String toString() => message;
}

class VoiceExpenseService {
  final SpeechToText _stt = SpeechToText();
  bool _initialized = false;

  bool get isListening => _stt.isListening;

  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      _initialized = await _stt.initialize(
        onError: (_) {},
        onStatus: (_) {},
      );
    } catch (_) {
      _initialized = false;
    }
    return _initialized;
  }

  Future<void> start({
    required void Function(String partial, bool isFinal) onResult,
  }) async {
    final ready = await initialize();
    if (!ready) {
      throw VoiceExpenseException(
        'Microphone permission was denied or speech recognition is unavailable.',
      );
    }

    try {
      await _stt.listen(
        onResult: (result) => onResult(
          result.recognizedWords,
          result.finalResult,
        ),
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
        ),
      );
    } catch (_) {
      throw VoiceExpenseException('Listening could not be started. Try again.');
    }
  }

  Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  Future<void> cancel() async {
    try {
      await _stt.cancel();
    } catch (_) {}
  }
}
