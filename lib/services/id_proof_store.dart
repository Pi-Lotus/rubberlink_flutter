import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps tappers' ID proofs (a photo or a PDF) in the app's own folder, so
/// they stay put even if the original is deleted from the phone.
class IdProofStore {
  IdProofStore._();

  static bool isPdf(String path) => path.toLowerCase().endsWith('.pdf');

  /// Asks how to add the proof (a photo from the gallery or a PDF), then
  /// copies it in. No camera. Returns the stored path, or null if they
  /// cancelled.
  static Future<String?> pick(BuildContext context) async {
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (key, icon, label) in const [
              ('gallery', Icons.photo_library, 'Choose photo'),
              ('pdf', Icons.picture_as_pdf, 'Choose PDF'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(context, key),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    switch (source) {
      case 'gallery':
        final photo = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
          maxWidth: 2000,
        );
        if (photo == null) return null;
        final ext = photo.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
        return _save(await photo.readAsBytes(), ext);
      case 'pdf':
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
        );
        if (file == null) return null;
        if ((file.extension ?? '').toLowerCase() != 'pdf') {
          throw StateError('Choose a PDF file.');
        }
        return _save(await file.readAsBytes(), 'pdf');
      default:
        return null;
    }
  }

  static Future<String> _save(Uint8List bytes, String ext) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}id_proofs');
    await dir.create(recursive: true);
    final out = File(
      '${dir.path}${Platform.pathSeparator}'
      'id_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    await out.writeAsBytes(bytes, flush: true);
    return out.path;
  }

  /// Removes a stored proof that is no longer used.
  static Future<void> discard(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
