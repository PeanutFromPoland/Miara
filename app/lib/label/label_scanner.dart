import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'label_reading.dart';

enum LabelSource { camera, gallery }

enum LabelScanStatus { recognized, cancelled, denied, unavailable, failed }

class LabelScan {
  const LabelScan(this.status, [this.lines = const []]);
  final LabelScanStatus status;
  final List<OcrLine> lines;
}

/// Źródło obrazu etykiety i lokalne OCR (RF-M18, ADR-019).
abstract class LabelScanner {
  Future<LabelScan> scan(LabelSource source);
}

/// Aparat lub galeria przez `image_picker` i OCR ML Kit z modelem łacińskim
/// dołączonym do aplikacji, więc pierwszy odczyt działa bez sieci.
///
/// Zdjęcie nie opuszcza telefonu. Kopia robocza utworzona przez wtyczkę
/// w pamięci podręcznej aplikacji jest usuwana zaraz po odczycie; oryginał
/// w galerii pozostaje nienaruszony.
class MlKitLabelScanner implements LabelScanner {
  MlKitLabelScanner({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<LabelScan> scan(LabelSource source) async {
    XFile? image;
    try {
      image = await _picker.pickImage(
        source: source == LabelSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        requestFullMetadata: false,
      );
    } on PlatformException catch (error) {
      return LabelScan(
        error.code.contains('access_denied')
            ? LabelScanStatus.denied
            : error.code == 'no_available_camera'
            ? LabelScanStatus.unavailable
            : LabelScanStatus.failed,
      );
    }
    if (image == null) return const LabelScan(LabelScanStatus.cancelled);

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      final lines = [
        for (final block in text.blocks)
          for (final line in block.lines)
            OcrLine(
              line.text,
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              right: line.boundingBox.right,
              bottom: line.boundingBox.bottom,
            ),
      ];
      return LabelScan(LabelScanStatus.recognized, lines);
    } catch (_) {
      return const LabelScan(LabelScanStatus.failed);
    } finally {
      await recognizer.close();
      await _discardCopy(image.path);
    }
  }

  /// Usuwa wyłącznie kopię w katalogu podręcznym aplikacji.
  static Future<void> _discardCopy(String path) async {
    if (!path.contains('/cache/')) return;
    try {
      await File(path).delete();
    } catch (_) {
      // Brak pliku nie jest błędem odczytu; system i tak czyści cache.
    }
  }
}
