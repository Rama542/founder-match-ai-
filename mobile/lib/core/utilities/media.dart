import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

class PickedFile {
  const PickedFile(this.bytes, this.name);
  final Uint8List bytes;
  final String name;
}

/// Cross-platform media pickers (Android, iOS and web all return bytes).
abstract final class MediaPicker {
  static Future<PickedFile?> image({double maxWidth = 1600}) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: maxWidth,
      imageQuality: 85,
    );
    if (x == null) return null;
    return PickedFile(await x.readAsBytes(), x.name);
  }

  static Future<PickedFile?> file({
    List<String> extensions = const ['pdf'],
  }) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (files.isEmpty) return null;
    final f = files.first;
    return PickedFile(await f.readAsBytes(), f.name);
  }
}
